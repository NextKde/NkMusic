#include "SidebarBlurAdapter.h"

#include <QEvent>
#include <QGuiApplication>
#include <QQuickWindow>
#include <utility>

#if defined(KMUSIC_HAVE_KWIN_BLUR)
#include <KWindowEffects>
#if __has_include(<config-kwindowsystem.h>)
#include <config-kwindowsystem.h>
#endif
#if defined(KWINDOWSYSTEM_HAVE_X11) && KWINDOWSYSTEM_HAVE_X11
#include <KX11Extras>
#define KMUSIC_CAN_USE_KX11 1
#endif
#endif

#if defined(KMUSIC_HAVE_KWIN_BLUR) && defined(KMUSIC_HAVE_WAYLAND_CLIENT) && defined(QT_FEATURE_wayland) && QT_FEATURE_wayland == 1
#include <QtGui/qguiapplication_platform.h>
#include <wayland-client.h>
#define KMUSIC_CAN_USE_WAYLAND_BLUR 1
#endif

SidebarBlurAdapter::SidebarBlurAdapter(QQuickItem *parent) : QQuickItem(parent)
{
    const QString platform = QGuiApplication::platformName();
    m_isWayland = platform.startsWith(QLatin1String("wayland"));
    m_isX11 = (platform == QLatin1String("xcb"));

#if defined(KMUSIC_CAN_USE_WAYLAND_BLUR)
    if (m_isWayland) {
        if (auto *wayland = qGuiApp->nativeInterface<QNativeInterface::QWaylandApplication>();
            wayland && wayland->display()) {
            // Do not gate on org.kde.KWin D-Bus visibility: xdg-dbus-proxy hides it
            // inside Flatpak even when wl_registry advertises the blur protocol.
            static constexpr wl_registry_listener listener = {
                [](void *data, wl_registry *, quint32 name, const char *interface, quint32) {
                    if (qstrcmp(interface, "org_kde_kwin_blur_manager")
                        && qstrcmp(interface, "ext_background_effect_manager_v1"))
                        return;
                    auto *self = static_cast<SidebarBlurAdapter *>(data);
                    self->m_managers.insert(name);
                    QMetaObject::invokeMethod(self, &SidebarBlurAdapter::sync, Qt::QueuedConnection);
                },
                [](void *data, wl_registry *, quint32 name) {
                    auto *self = static_cast<SidebarBlurAdapter *>(data);
                    if (self->m_managers.remove(name))
                        QMetaObject::invokeMethod(self, &SidebarBlurAdapter::sync, Qt::QueuedConnection);
                }
            };
            m_registry = wl_display_get_registry(wayland->display());
            if (m_registry)
                wl_registry_add_listener(m_registry, &listener, this);
        }
    }
#endif

#if defined(KMUSIC_CAN_USE_KX11)
    if (m_isX11) {
        connect(KX11Extras::self(), &KX11Extras::compositingChanged,
                this, [this](bool) { sync(); });
    }
#endif

    connect(this, &QQuickItem::windowChanged, this, &SidebarBlurAdapter::attach);
    connect(this, &QQuickItem::visibleChanged, this, &SidebarBlurAdapter::sync);
    connect(this, &QQuickItem::enabledChanged, this, &SidebarBlurAdapter::sync);
    connect(this, &QQuickItem::parentChanged, this, &SidebarBlurAdapter::watchParents);
    watchParents();
    attach(window());
}

SidebarBlurAdapter::~SidebarBlurAdapter()
{
    attach(nullptr);
#if defined(KMUSIC_CAN_USE_WAYLAND_BLUR)
    if (m_registry)
        wl_registry_destroy(m_registry);
#endif
}

void SidebarBlurAdapter::attach(QQuickWindow *window)
{
    if (m_window) {
        m_window->removeEventFilter(this);
        disconnect(m_window, &QWindow::visibilityChanged, this, &SidebarBlurAdapter::sync);
#if defined(KMUSIC_HAVE_KWIN_BLUR)
        if (m_active)
            KWindowEffects::enableBlurBehind(m_window, false);
#endif
    }
    m_window = window;
    m_dpr = 0;
    if (window) {
        window->installEventFilter(this);
        connect(window, &QWindow::visibilityChanged, this, &SidebarBlurAdapter::sync);
    }
    sync();
}

void SidebarBlurAdapter::watchParents()
{
    for (const auto &connection : std::as_const(m_parents))
        disconnect(connection);
    m_parents.clear();
    for (auto *item = parentItem(); item; item = item->parentItem()) {
        m_parents << connect(item, &QQuickItem::parentChanged, this, &SidebarBlurAdapter::watchParents)
                  << connect(item, &QQuickItem::xChanged, this, &SidebarBlurAdapter::sync)
                  << connect(item, &QQuickItem::yChanged, this, &SidebarBlurAdapter::sync)
                  << connect(item, &QQuickItem::clipChanged, this, &SidebarBlurAdapter::sync)
                  << connect(item, &QQuickItem::widthChanged, this, &SidebarBlurAdapter::sync)
                  << connect(item, &QQuickItem::heightChanged, this, &SidebarBlurAdapter::sync);
    }
    sync();
}

void SidebarBlurAdapter::sync()
{
    auto *w = m_window.data();
    const bool hasAlpha = w && w->format().alphaBufferSize() > 0;
    bool nextComposited = false;
    if (hasAlpha) {
        if (m_isWayland) {
            nextComposited = true;
        } else if (m_isX11) {
#if defined(KMUSIC_CAN_USE_KX11)
            nextComposited = KX11Extras::compositingActive();
#endif
        }
    }

    QRect nextRegion;
    bool canRequestBlur = false;
#if defined(KMUSIC_HAVE_KWIN_BLUR)
    if (w && w->isVisible() && w->handle()
        && w->visibility() != QWindow::Minimized && w->visibility() != QWindow::FullScreen
        && isVisible() && isEnabled() && hasAlpha) {
#if defined(KMUSIC_CAN_USE_WAYLAND_BLUR)
        if (m_isWayland && !m_managers.isEmpty()
            && KWindowEffects::isEffectAvailable(KWindowEffects::BlurBehind)) {
            canRequestBlur = true;
        }
#endif
#if defined(KMUSIC_CAN_USE_KX11)
        if (m_isX11 && nextComposited
            && KWindowEffects::isEffectAvailable(KWindowEffects::BlurBehind)) {
            canRequestBlur = true;
        }
#endif
    }
    if (canRequestBlur) {
        auto bounds = mapRectToScene(boundingRect()).intersected(QRectF(QPointF(), w->size()));
        for (auto *item = parentItem(); item && !bounds.isEmpty(); item = item->parentItem()) {
            if (item->clip())
                bounds = bounds.intersected(item->mapRectToScene(item->clipRect()));
        }
        if (!bounds.isEmpty())
            nextRegion = bounds.toAlignedRect();
    }
#else
    Q_UNUSED(canRequestBlur);
#endif

    const bool nextActive = !nextRegion.isEmpty();
    const qreal dpr = w ? w->devicePixelRatio() : 0;
    const bool regionChanged = (nextRegion != m_region) || (m_active && m_dpr != dpr);
    const bool activeDidChange = (nextActive != m_active);
    const bool compositedDidChange = (nextComposited != m_composited);

    m_region = nextRegion;
    m_dpr = dpr;
    m_active = nextActive;
    m_composited = nextComposited;

#if defined(KMUSIC_HAVE_KWIN_BLUR)
    if (w && (regionChanged || activeDidChange)) {
        KWindowEffects::enableBlurBehind(w, m_active, QRegion(m_region));
    }
#else
    Q_UNUSED(regionChanged);
#endif

    if (compositedDidChange)
        emit compositedChanged();
    if (activeDidChange)
        emit activeChanged();
}

bool SidebarBlurAdapter::eventFilter(QObject *object, QEvent *event)
{
    if (object == m_window && (event->type() == QEvent::Expose || event->type() == QEvent::Resize
                               || event->type() == QEvent::DevicePixelRatioChange))
        sync();
    return QQuickItem::eventFilter(object, event);
}

void SidebarBlurAdapter::geometryChange(const QRectF &geometry, const QRectF &oldGeometry)
{
    QQuickItem::geometryChange(geometry, oldGeometry);
    sync();
}
