#include "SystemTrayService.h"

#include "MusicController.h"

#include <QCoreApplication>
#include <QDBusAbstractAdaptor>
#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDBusPendingCall>
#include <QDBusPendingCallWatcher>
#include <QDBusServiceWatcher>
#include <QImage>
#include <QLinearGradient>
#include <QPainter>
#include <QPainterPath>
#include <QPixmap>

QDBusArgument &operator<<(QDBusArgument &arg, const SniIconPixmap &pixmap)
{
    arg.beginStructure();
    arg << pixmap.width << pixmap.height << pixmap.data;
    arg.endStructure();
    return arg;
}

const QDBusArgument &operator>>(const QDBusArgument &arg, SniIconPixmap &pixmap)
{
    arg.beginStructure();
    arg >> pixmap.width >> pixmap.height >> pixmap.data;
    arg.endStructure();
    return arg;
}

QDBusArgument &operator<<(QDBusArgument &arg, const SniToolTip &tooltip)
{
    arg.beginStructure();
    arg << tooltip.iconName << tooltip.iconPixmap << tooltip.title << tooltip.subTitle;
    arg.endStructure();
    return arg;
}

const QDBusArgument &operator>>(const QDBusArgument &arg, SniToolTip &tooltip)
{
    arg.beginStructure();
    arg >> tooltip.iconName >> tooltip.iconPixmap >> tooltip.title >> tooltip.subTitle;
    arg.endStructure();
    return arg;
}

QDBusArgument &operator<<(QDBusArgument &arg, const DBusMenuLayoutItem &item)
{
    arg.beginStructure();
    arg << item.id << item.properties;
    arg.beginArray(qMetaTypeId<QDBusVariant>());
    for (const auto &child : item.children)
        arg << QDBusVariant(QVariant::fromValue(child));
    arg.endArray();
    arg.endStructure();
    return arg;
}

const QDBusArgument &operator>>(const QDBusArgument &arg, DBusMenuLayoutItem &item)
{
    arg.beginStructure();
    arg >> item.id >> item.properties;
    item.children.clear();
    arg.beginArray();
    while (!arg.atEnd()) {
        QDBusVariant variant;
        arg >> variant;
        if (variant.variant().canConvert<DBusMenuLayoutItem>())
            item.children.append(variant.variant().value<DBusMenuLayoutItem>());
    }
    arg.endArray();
    arg.endStructure();
    return arg;
}

QDBusArgument &operator<<(QDBusArgument &arg, const DBusMenuItemProps &props)
{
    arg.beginStructure();
    arg << props.id << props.properties;
    arg.endStructure();
    return arg;
}

const QDBusArgument &operator>>(const QDBusArgument &arg, DBusMenuItemProps &props)
{
    arg.beginStructure();
    arg >> props.id >> props.properties;
    arg.endStructure();
    return arg;
}

QDBusArgument &operator<<(QDBusArgument &arg, const DBusMenuItemRemovedProps &props)
{
    arg.beginStructure();
    arg << props.id << props.properties;
    arg.endStructure();
    return arg;
}

const QDBusArgument &operator>>(const QDBusArgument &arg, DBusMenuItemRemovedProps &props)
{
    arg.beginStructure();
    arg >> props.id >> props.properties;
    arg.endStructure();
    return arg;
}

QDBusArgument &operator<<(QDBusArgument &arg, const DBusMenuEvent &event)
{
    arg.beginStructure();
    arg << event.id << event.eventId << event.data << event.timestamp;
    arg.endStructure();
    return arg;
}

const QDBusArgument &operator>>(const QDBusArgument &arg, DBusMenuEvent &event)
{
    arg.beginStructure();
    arg >> event.id >> event.eventId >> event.data >> event.timestamp;
    arg.endStructure();
    return arg;
}

namespace {

constexpr auto sniObjectPath = "/StatusNotifierItem";
constexpr auto menuObjectPath = "/MenuBar";
constexpr auto watcherService = "org.kde.StatusNotifierWatcher";
constexpr auto watcherPath = "/StatusNotifierWatcher";
constexpr auto watcherInterface = "org.kde.StatusNotifierWatcher";

void registerTrayMetaTypes()
{
    static bool registered = false;
    if (registered)
        return;
    registered = true;
    qDBusRegisterMetaType<SniIconPixmap>();
    qDBusRegisterMetaType<SniIconPixmapList>();
    qDBusRegisterMetaType<SniToolTip>();
    qDBusRegisterMetaType<DBusMenuLayoutItem>();
    qDBusRegisterMetaType<DBusMenuItemProps>();
    qDBusRegisterMetaType<DBusMenuItemPropsList>();
    qDBusRegisterMetaType<DBusMenuItemRemovedProps>();
    qDBusRegisterMetaType<DBusMenuItemRemovedPropsList>();
    qDBusRegisterMetaType<DBusMenuEvent>();
    qDBusRegisterMetaType<DBusMenuEventList>();
    qDBusRegisterMetaType<QList<int>>();
}

QImage renderAppIconImage(int size)
{
    QImage image(size, size, QImage::Format_ARGB32);
    image.fill(Qt::transparent);

    QPainter painter(&image);
    painter.setRenderHint(QPainter::Antialiasing, true);
    const qreal s = size / 128.0;
    painter.scale(s, s);

    // Squircle badge mirroring data/kmusic.svg.
    QPainterPath tile;
    tile.addRoundedRect(QRectF(12.0, 10.0, 104.0, 104.0), 28.0, 28.0);

    QLinearGradient bg(0.0, 10.0, 0.0, 114.0);
    bg.setColorAt(0.0, QColor(0xff, 0x81, 0x9b));
    bg.setColorAt(1.0, QColor(0xde, 0x3e, 0x69));
    painter.fillPath(tile, bg);

    painter.setPen(QPen(QColor(0x7b, 0x29, 0x48, 42), 1.5));
    painter.drawPath(tile);

    // Subtle top specular highlight.
    painter.setPen(QPen(QColor(255, 255, 255, 130), 2.0, Qt::SolidLine, Qt::RoundCap));
    painter.drawLine(QPointF(34.0, 15.0), QPointF(94.0, 15.0));

    // Crisp ivory double-eighth-note silhouette.
    QPainterPath note;
    note.moveTo(52.0, 45.0);
    note.lineTo(52.0, 83.0);
    note.cubicTo(49.0, 81.0, 44.0, 81.0, 40.0, 83.0);
    note.cubicTo(33.0, 86.0, 30.0, 92.0, 33.0, 96.0);
    note.cubicTo(36.0, 101.0, 43.0, 101.0, 49.0, 98.0);
    note.cubicTo(55.0, 95.0, 58.0, 91.0, 58.0, 85.0);
    note.lineTo(58.0, 55.0);
    note.lineTo(86.0, 49.0);
    note.lineTo(86.0, 75.0);
    note.cubicTo(83.0, 73.0, 78.0, 73.0, 74.0, 75.0);
    note.cubicTo(67.0, 78.0, 64.0, 84.0, 67.0, 88.0);
    note.cubicTo(70.0, 93.0, 77.0, 93.0, 83.0, 90.0);
    note.cubicTo(89.0, 87.0, 92.0, 83.0, 92.0, 77.0);
    note.lineTo(92.0, 32.0);
    note.closeSubpath();

    QPainterPath shadow = note.translated(0.0, 2.5);
    painter.fillPath(shadow, QColor(0x7b, 0x23, 0x42, 42));

    QLinearGradient ivory(0.0, 32.0, 0.0, 100.0);
    ivory.setColorAt(0.0, QColor(0xff, 0xff, 0xff));
    ivory.setColorAt(1.0, QColor(0xf1, 0xf0, 0xeb));
    painter.fillPath(note, ivory);

    painter.end();
    return image;
}

class StatusNotifierItemAdaptor final : public QDBusAbstractAdaptor {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kde.StatusNotifierItem")
    Q_CLASSINFO("D-Bus Introspection",
        "<interface name=\"org.kde.StatusNotifierItem\">\n"
        "  <property name=\"Category\" type=\"s\" access=\"read\"/>\n"
        "  <property name=\"Id\" type=\"s\" access=\"read\"/>\n"
        "  <property name=\"Title\" type=\"s\" access=\"read\"/>\n"
        "  <property name=\"Status\" type=\"s\" access=\"read\"/>\n"
        "  <property name=\"WindowId\" type=\"u\" access=\"read\"/>\n"
        "  <property name=\"IconThemePath\" type=\"s\" access=\"read\"/>\n"
        "  <property name=\"IconName\" type=\"s\" access=\"read\"/>\n"
        "  <property name=\"IconPixmap\" type=\"a(iiay)\" access=\"read\">\n"
        "    <annotation name=\"org.qtproject.QtDBus.QtTypeName\" value=\"SniIconPixmapList\"/>\n"
        "  </property>\n"
        "  <property name=\"OverlayIconName\" type=\"s\" access=\"read\"/>\n"
        "  <property name=\"OverlayIconPixmap\" type=\"a(iiay)\" access=\"read\">\n"
        "    <annotation name=\"org.qtproject.QtDBus.QtTypeName\" value=\"SniIconPixmapList\"/>\n"
        "  </property>\n"
        "  <property name=\"AttentionIconName\" type=\"s\" access=\"read\"/>\n"
        "  <property name=\"AttentionIconPixmap\" type=\"a(iiay)\" access=\"read\">\n"
        "    <annotation name=\"org.qtproject.QtDBus.QtTypeName\" value=\"SniIconPixmapList\"/>\n"
        "  </property>\n"
        "  <property name=\"AttentionMovieName\" type=\"s\" access=\"read\"/>\n"
        "  <property name=\"ToolTip\" type=\"(sa(iiay)ss)\" access=\"read\">\n"
        "    <annotation name=\"org.qtproject.QtDBus.QtTypeName\" value=\"SniToolTip\"/>\n"
        "  </property>\n"
        "  <property name=\"ItemIsMenu\" type=\"b\" access=\"read\"/>\n"
        "  <property name=\"Menu\" type=\"o\" access=\"read\"/>\n"
        "  <method name=\"Activate\">\n"
        "    <arg name=\"x\" type=\"i\" direction=\"in\"/>\n"
        "    <arg name=\"y\" type=\"i\" direction=\"in\"/>\n"
        "  </method>\n"
        "  <method name=\"SecondaryActivate\">\n"
        "    <arg name=\"x\" type=\"i\" direction=\"in\"/>\n"
        "    <arg name=\"y\" type=\"i\" direction=\"in\"/>\n"
        "  </method>\n"
        "  <method name=\"ContextMenu\">\n"
        "    <arg name=\"x\" type=\"i\" direction=\"in\"/>\n"
        "    <arg name=\"y\" type=\"i\" direction=\"in\"/>\n"
        "  </method>\n"
        "  <method name=\"Scroll\">\n"
        "    <arg name=\"delta\" type=\"i\" direction=\"in\"/>\n"
        "    <arg name=\"orientation\" type=\"s\" direction=\"in\"/>\n"
        "  </method>\n"
        "  <signal name=\"NewTitle\"/>\n"
        "  <signal name=\"NewIcon\"/>\n"
        "  <signal name=\"NewToolTip\"/>\n"
        "  <signal name=\"NewStatus\">\n"
        "    <arg name=\"status\" type=\"s\"/>\n"
        "  </signal>\n"
        "</interface>\n")

    Q_PROPERTY(QString Category READ category CONSTANT)
    Q_PROPERTY(QString Id READ id CONSTANT)
    Q_PROPERTY(QString Title READ title)
    Q_PROPERTY(QString Status READ status)
    Q_PROPERTY(uint WindowId READ windowId CONSTANT)
    Q_PROPERTY(QString IconThemePath READ iconThemePath CONSTANT)
    Q_PROPERTY(QString IconName READ iconName)
    Q_PROPERTY(SniIconPixmapList IconPixmap READ iconPixmap)
    Q_PROPERTY(QString OverlayIconName READ overlayIconName CONSTANT)
    Q_PROPERTY(SniIconPixmapList OverlayIconPixmap READ emptyPixmaps CONSTANT)
    Q_PROPERTY(QString AttentionIconName READ attentionIconName CONSTANT)
    Q_PROPERTY(SniIconPixmapList AttentionIconPixmap READ emptyPixmaps CONSTANT)
    Q_PROPERTY(QString AttentionMovieName READ attentionMovieName CONSTANT)
    Q_PROPERTY(SniToolTip ToolTip READ toolTip)
    Q_PROPERTY(bool ItemIsMenu READ itemIsMenu CONSTANT)
    Q_PROPERTY(QDBusObjectPath Menu READ menu CONSTANT)

public:
    StatusNotifierItemAdaptor(SystemTrayService *service, MusicController *controller,
                              const SniIconPixmapList &pixmaps, QObject *parent)
        : QDBusAbstractAdaptor(parent)
        , m_service(service)
        , m_controller(controller)
        , m_pixmaps(pixmaps)
    {
        setAutoRelaySignals(false);
    }

    QString category() const { return QStringLiteral("ApplicationStatus"); }
    QString id() const { return QStringLiteral("kmusic"); }
    QString title() const { return QStringLiteral("KMusic"); }
    QString status() const { return QStringLiteral("Active"); }
    uint windowId() const { return 0; }
    QString iconThemePath() const { return QString(); }
    QString iconName() const
    {
        return QIcon::hasThemeIcon(QStringLiteral("kmusic")) ? QStringLiteral("kmusic") : QString();
    }
    SniIconPixmapList iconPixmap() const { return m_pixmaps; }
    QString overlayIconName() const { return QString(); }
    SniIconPixmapList emptyPixmaps() const { return {}; }
    QString attentionIconName() const { return QString(); }
    QString attentionMovieName() const { return QString(); }
    bool itemIsMenu() const { return false; }
    QDBusObjectPath menu() const { return QDBusObjectPath(QString::fromLatin1(menuObjectPath)); }

    SniToolTip toolTip() const
    {
        SniToolTip tip;
        tip.iconName = iconName();
        tip.iconPixmap = m_pixmaps;
        const QString state = m_controller->playbackState();
        if (state == QLatin1String("Playing")) {
            tip.title = m_service->chinese() ? QStringLiteral("KMusic — 正在播放")
                                             : QStringLiteral("KMusic — Playing");
        } else if (state == QLatin1String("Paused")) {
            tip.title = m_service->chinese() ? QStringLiteral("KMusic — 已暂停")
                                             : QStringLiteral("KMusic — Paused");
        } else {
            tip.title = QStringLiteral("KMusic");
        }
        if (m_controller->currentTrackId() > 0 && !m_controller->currentTitle().isEmpty()) {
            const QString artist = m_controller->currentArtist();
            tip.subTitle = artist.isEmpty()
                ? m_controller->currentTitle()
                : m_controller->currentTitle() + QStringLiteral(" — ") + artist;
        } else {
            tip.subTitle = m_service->chinese() ? QStringLiteral("暂无播放")
                                                : QStringLiteral("Nothing playing");
        }
        return tip;
    }

public slots:
    void Activate(int, int) { emit m_service->activateRequested(); }
    void SecondaryActivate(int, int) { m_controller->togglePlayPause(); }
    void ContextMenu(int, int) {}
    void Scroll(int delta, const QString &orientation)
    {
        if (orientation == QLatin1String("horizontal"))
            return;
        const double step = delta > 0 ? 0.05 : -0.05;
        m_controller->setVolume(qBound(0.0, m_controller->volume() + step, 1.0));
    }

signals:
    void NewTitle();
    void NewIcon();
    void NewToolTip();
    void NewStatus(const QString &status);

private:
    SystemTrayService *m_service;
    MusicController *m_controller;
    SniIconPixmapList m_pixmaps;
};

class DBusMenuAdaptor final : public QDBusAbstractAdaptor {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "com.canonical.dbusmenu")
    Q_CLASSINFO("D-Bus Introspection",
        "<interface name=\"com.canonical.dbusmenu\">\n"
        "  <property name=\"Version\" type=\"u\" access=\"read\"/>\n"
        "  <property name=\"TextDirection\" type=\"s\" access=\"read\"/>\n"
        "  <property name=\"Status\" type=\"s\" access=\"read\"/>\n"
        "  <property name=\"IconThemePath\" type=\"as\" access=\"read\"/>\n"
        "  <method name=\"GetLayout\">\n"
        "    <arg name=\"parentId\" type=\"i\" direction=\"in\"/>\n"
        "    <arg name=\"recursionDepth\" type=\"i\" direction=\"in\"/>\n"
        "    <arg name=\"propertyNames\" type=\"as\" direction=\"in\"/>\n"
        "    <arg name=\"revision\" type=\"u\" direction=\"out\"/>\n"
        "    <arg name=\"layout\" type=\"(ia{sv}av)\" direction=\"out\"/>\n"
        "    <annotation name=\"org.qtproject.QtDBus.QtTypeName.Out1\" value=\"DBusMenuLayoutItem\"/>\n"
        "  </method>\n"
        "  <method name=\"GetGroupProperties\">\n"
        "    <arg name=\"ids\" type=\"ai\" direction=\"in\"/>\n"
        "    <arg name=\"propertyNames\" type=\"as\" direction=\"in\"/>\n"
        "    <arg name=\"properties\" type=\"a(ia{sv})\" direction=\"out\"/>\n"
        "    <annotation name=\"org.qtproject.QtDBus.QtTypeName.Out0\" value=\"DBusMenuItemPropsList\"/>\n"
        "  </method>\n"
        "  <method name=\"GetProperty\">\n"
        "    <arg name=\"id\" type=\"i\" direction=\"in\"/>\n"
        "    <arg name=\"name\" type=\"s\" direction=\"in\"/>\n"
        "    <arg name=\"value\" type=\"v\" direction=\"out\"/>\n"
        "  </method>\n"
        "  <method name=\"Event\">\n"
        "    <arg name=\"id\" type=\"i\" direction=\"in\"/>\n"
        "    <arg name=\"eventId\" type=\"s\" direction=\"in\"/>\n"
        "    <arg name=\"data\" type=\"v\" direction=\"in\"/>\n"
        "    <arg name=\"timestamp\" type=\"u\" direction=\"in\"/>\n"
        "  </method>\n"
        "  <method name=\"EventGroup\">\n"
        "    <arg name=\"events\" type=\"a(isvu)\" direction=\"in\"/>\n"
        "    <annotation name=\"org.qtproject.QtDBus.QtTypeName.In0\" value=\"DBusMenuEventList\"/>\n"
        "    <arg name=\"idErrors\" type=\"ai\" direction=\"out\"/>\n"
        "  </method>\n"
        "  <method name=\"AboutToShow\">\n"
        "    <arg name=\"id\" type=\"i\" direction=\"in\"/>\n"
        "    <arg name=\"needUpdate\" type=\"b\" direction=\"out\"/>\n"
        "  </method>\n"
        "  <method name=\"AboutToShowGroup\">\n"
        "    <arg name=\"ids\" type=\"ai\" direction=\"in\"/>\n"
        "    <arg name=\"updatesNeeded\" type=\"ai\" direction=\"out\"/>\n"
        "    <arg name=\"idErrors\" type=\"ai\" direction=\"out\"/>\n"
        "  </method>\n"
        "  <signal name=\"ItemsPropertiesUpdated\">\n"
        "    <arg name=\"updatedProps\" type=\"a(ia{sv})\"/>\n"
        "    <annotation name=\"org.qtproject.QtDBus.QtTypeName.Out0\" value=\"DBusMenuItemPropsList\"/>\n"
        "    <arg name=\"removedProps\" type=\"a(ias)\"/>\n"
        "    <annotation name=\"org.qtproject.QtDBus.QtTypeName.Out1\" value=\"DBusMenuItemRemovedPropsList\"/>\n"
        "  </signal>\n"
        "  <signal name=\"LayoutUpdated\">\n"
        "    <arg name=\"revision\" type=\"u\"/>\n"
        "    <arg name=\"parent\" type=\"i\"/>\n"
        "  </signal>\n"
        "  <signal name=\"ItemActivationRequested\">\n"
        "    <arg name=\"id\" type=\"i\"/>\n"
        "    <arg name=\"timestamp\" type=\"u\"/>\n"
        "  </signal>\n"
        "</interface>\n")

    Q_PROPERTY(uint Version READ version CONSTANT)
    Q_PROPERTY(QString TextDirection READ textDirection CONSTANT)
    Q_PROPERTY(QString Status READ status CONSTANT)
    Q_PROPERTY(QStringList IconThemePath READ iconThemePath CONSTANT)

public:
    DBusMenuAdaptor(SystemTrayService *service, QObject *parent)
        : QDBusAbstractAdaptor(parent)
        , m_service(service)
    {
        setAutoRelaySignals(false);
    }

    uint version() const { return 3u; }
    QString textDirection() const { return QStringLiteral("ltr"); }
    QString status() const { return QStringLiteral("normal"); }
    QStringList iconThemePath() const { return {}; }

public slots:
    uint GetLayout(int parentId, int recursionDepth, const QStringList &, DBusMenuLayoutItem &layout)
    {
        layout = m_service->buildMenuLayout(parentId, recursionDepth);
        return m_service->menuRevision();
    }

    DBusMenuItemPropsList GetGroupProperties(const QList<int> &ids, const QStringList &propertyNames)
    {
        DBusMenuItemPropsList result;
        const QList<int> targetIds = ids.isEmpty()
            ? QList<int>{0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11}
            : ids;
        for (const int id : targetIds) {
            const QVariantMap allProps = m_service->menuItemProperties(id);
            if (allProps.isEmpty())
                continue;
            DBusMenuItemProps entry;
            entry.id = id;
            if (propertyNames.isEmpty()) {
                entry.properties = allProps;
            } else {
                for (const QString &name : propertyNames) {
                    if (allProps.contains(name))
                        entry.properties.insert(name, allProps.value(name));
                }
            }
            result.append(entry);
        }
        return result;
    }

    QDBusVariant GetProperty(int id, const QString &name)
    {
        const QVariantMap props = m_service->menuItemProperties(id);
        return QDBusVariant(props.value(name));
    }

    void Event(int id, const QString &eventId, const QDBusVariant &, uint)
    {
        m_service->handleMenuEvent(id, eventId);
    }

    QList<int> EventGroup(const DBusMenuEventList &events)
    {
        QList<int> errors;
        for (const auto &ev : events)
            m_service->handleMenuEvent(ev.id, ev.eventId);
        return errors;
    }

    bool AboutToShow(int) { return true; }

    QList<int> AboutToShowGroup(const QList<int> &ids, QList<int> &idErrors)
    {
        idErrors.clear();
        return ids;
    }

signals:
    void ItemsPropertiesUpdated(const DBusMenuItemPropsList &updatedProps,
                                const DBusMenuItemRemovedPropsList &removedProps);
    void LayoutUpdated(uint revision, int parent);
    void ItemActivationRequested(int id, uint timestamp);

private:
    SystemTrayService *m_service;
};

} // namespace

SystemTrayService::SystemTrayService(MusicController *controller, QObject *parent)
    : QObject(parent)
    , m_controller(controller)
    , m_serviceName(QStringLiteral("org.kde.StatusNotifierItem-%1-1").arg(QCoreApplication::applicationPid()))
    , m_iconPixmaps(buildSniPixmaps())
{
    registerTrayMetaTypes();

    m_sniHost = new QObject(this);
    m_menuHost = new QObject(this);
    m_sniAdaptor = new StatusNotifierItemAdaptor(this, m_controller, m_iconPixmaps, m_sniHost);
    m_menuAdaptor = new DBusMenuAdaptor(this, m_menuHost);

    m_watcher = new QDBusServiceWatcher(
        QString::fromLatin1(watcherService),
        QDBusConnection::sessionBus(),
        QDBusServiceWatcher::WatchForRegistration | QDBusServiceWatcher::WatchForUnregistration,
        this);
    connect(m_watcher, &QDBusServiceWatcher::serviceRegistered, this, [this] {
        if (m_enabled && !m_quitting)
            registerWithWatcher();
    });
    connect(m_watcher, &QDBusServiceWatcher::serviceUnregistered, this, [this] {
        setRegistered(false);
    });

    connect(m_controller, &MusicController::currentTrackChanged, this, &SystemTrayService::notifyTrackState);
    connect(m_controller, &MusicController::playbackStateChanged, this, &SystemTrayService::notifyTrackState);
    connect(m_controller, &MusicController::queueChanged, this, &SystemTrayService::bumpMenuLayout);
    if (auto *app = QCoreApplication::instance())
        connect(app, &QCoreApplication::aboutToQuit, this, &SystemTrayService::prepareQuit);

    if (m_enabled)
        registerObjects();
}

SystemTrayService::~SystemTrayService()
{
    m_quitting = true;
    unregisterObjects();
}

QIcon SystemTrayService::buildAppIcon()
{
    QIcon icon;
    for (const int size : {16, 22, 32, 48, 64, 128})
        icon.addPixmap(QPixmap::fromImage(renderAppIconImage(size)));
    return icon;
}

SniIconPixmapList SystemTrayService::buildSniPixmaps()
{
    SniIconPixmapList list;
    for (const int size : {22, 32, 48, 64}) {
        const QImage image = renderAppIconImage(size);
        QByteArray bytes;
        bytes.resize(size * size * 4);
        int offset = 0;
        for (int y = 0; y < size; ++y) {
            const QRgb *line = reinterpret_cast<const QRgb *>(image.constScanLine(y));
            for (int x = 0; x < size; ++x) {
                const QRgb pixel = line[x];
                // freedesktop/KDE StatusNotifierItem requires network-byte-order (big-endian) ARGB32.
                bytes[offset++] = static_cast<char>(qAlpha(pixel));
                bytes[offset++] = static_cast<char>(qRed(pixel));
                bytes[offset++] = static_cast<char>(qGreen(pixel));
                bytes[offset++] = static_cast<char>(qBlue(pixel));
            }
        }
        list.append(SniIconPixmap{size, size, bytes});
    }
    return list;
}

void SystemTrayService::setEnabled(bool enabled)
{
    if (m_quitting || m_enabled == enabled)
        return;
    m_enabled = enabled;
    if (m_enabled)
        registerObjects();
    else
        unregisterObjects();
    emit enabledChanged();
}

void SystemTrayService::prepareQuit()
{
    m_quitting = true;
    unregisterObjects();
}

void SystemTrayService::setMainWindowVisible(bool visible)
{
    if (m_mainWindowVisible == visible)
        return;
    m_mainWindowVisible = visible;
    bumpMenuLayout();
    emit mainWindowVisibleChanged();
}

void SystemTrayService::setMiniPlayerVisible(bool visible)
{
    if (m_miniPlayerVisible == visible)
        return;
    m_miniPlayerVisible = visible;
    bumpMenuLayout();
    emit miniPlayerVisibleChanged();
}

void SystemTrayService::setChinese(bool chinese)
{
    if (m_chinese == chinese)
        return;
    m_chinese = chinese;
    notifyTrackState();
}

void SystemTrayService::setRegistered(bool registered)
{
    if (m_registered == registered)
        return;
    m_registered = registered;
    emit registeredChanged();
}

void SystemTrayService::registerObjects()
{
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected())
        return;
    if (!m_objectsRegistered) {
        const bool sniOk = bus.registerObject(
            QString::fromLatin1(sniObjectPath), m_sniHost, QDBusConnection::ExportAdaptors);
        const bool menuOk = bus.registerObject(
            QString::fromLatin1(menuObjectPath), m_menuHost, QDBusConnection::ExportAdaptors);
        if (!sniOk || !menuOk) {
            if (sniOk)
                bus.unregisterObject(QString::fromLatin1(sniObjectPath));
            if (menuOk)
                bus.unregisterObject(QString::fromLatin1(menuObjectPath));
            return;
        }
        m_objectsRegistered = true;
    }
    if (!m_serviceRegistered) {
        m_serviceRegistered = bus.registerService(m_serviceName);
    }
    registerWithWatcher();
}

void SystemTrayService::unregisterObjects()
{
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (m_serviceRegistered) {
        bus.unregisterService(m_serviceName);
        m_serviceRegistered = false;
    }
    if (m_objectsRegistered) {
        bus.unregisterObject(QString::fromLatin1(menuObjectPath));
        bus.unregisterObject(QString::fromLatin1(sniObjectPath));
        m_objectsRegistered = false;
    }
    setRegistered(false);
}

void SystemTrayService::registerWithWatcher()
{
    if (!m_enabled || m_quitting || !m_objectsRegistered)
        return;
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected())
        return;
    QDBusInterface watcher(
        QString::fromLatin1(watcherService),
        QString::fromLatin1(watcherPath),
        QString::fromLatin1(watcherInterface),
        bus);
    if (!watcher.isValid()) {
        setRegistered(false);
        return;
    }
    const QString registrationTarget =
        m_serviceRegistered ? m_serviceName : QString::fromLatin1(sniObjectPath);
    const QDBusPendingCall call = watcher.asyncCall(QStringLiteral("RegisterStatusNotifierItem"), registrationTarget);
    auto *callWatcher = new QDBusPendingCallWatcher(call, this);
    connect(callWatcher, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *finished) {
        const bool ok = !finished->isError() && m_enabled && !m_quitting && m_objectsRegistered;
        setRegistered(ok);
        finished->deleteLater();
    });
}

void SystemTrayService::notifyTrackState()
{
    if (m_quitting)
        return;
    bumpMenuLayout();
    if (m_objectsRegistered) {
        auto *adaptor = static_cast<StatusNotifierItemAdaptor *>(m_sniAdaptor);
        emit adaptor->NewToolTip();
    }
}

void SystemTrayService::bumpMenuLayout()
{
    if (m_quitting)
        return;
    ++m_menuRevision;
    if (m_objectsRegistered) {
        auto *adaptor = static_cast<DBusMenuAdaptor *>(m_menuAdaptor);
        emit adaptor->LayoutUpdated(m_menuRevision, 0);
    }
}

QString SystemTrayService::trText(const char *en, const char *zh) const
{
    return m_chinese ? QString::fromUtf8(zh) : QString::fromUtf8(en);
}

QVariantMap SystemTrayService::menuItemProperties(qint32 id) const
{
    const bool hasTrack = m_controller->currentTrackId() > 0;
    const bool playing = m_controller->playbackState() == QLatin1String("Playing");
    switch (id) {
    case 0:
        return {{QStringLiteral("children-display"), QStringLiteral("submenu")}};
    case 1: {
        QString label = trText("Nothing playing", "暂无播放");
        if (hasTrack && !m_controller->currentTitle().isEmpty()) {
            const QString artist = m_controller->currentArtist();
            label = QStringLiteral("♪ ") + m_controller->currentTitle()
                + (artist.isEmpty() ? QString() : QStringLiteral(" — ") + artist);
            if (label.size() > 48)
                label = label.left(47) + QStringLiteral("…");
        }
        return {
            {QStringLiteral("label"), label},
            {QStringLiteral("enabled"), false},
            {QStringLiteral("visible"), true},
        };
    }
    case 2:
    case 6:
    case 10:
        return {
            {QStringLiteral("type"), QStringLiteral("separator")},
            {QStringLiteral("visible"), true},
        };
    case 3:
        return {
            {QStringLiteral("label"), playing ? trText("Pause", "暂停") : trText("Play", "播放")},
            {QStringLiteral("icon-name"), playing ? QStringLiteral("media-playback-pause") : QStringLiteral("media-playback-start")},
            {QStringLiteral("enabled"), hasTrack},
            {QStringLiteral("visible"), true},
        };
    case 4:
        return {
            {QStringLiteral("label"), trText("Previous", "上一首")},
            {QStringLiteral("icon-name"), QStringLiteral("media-skip-backward")},
            {QStringLiteral("enabled"), m_controller->canGoPrevious()},
            {QStringLiteral("visible"), true},
        };
    case 5:
        return {
            {QStringLiteral("label"), trText("Next", "下一首")},
            {QStringLiteral("icon-name"), QStringLiteral("media-skip-forward")},
            {QStringLiteral("enabled"), m_controller->canGoNext()},
            {QStringLiteral("visible"), true},
        };
    case 7:
        return {
            {QStringLiteral("label"), m_mainWindowVisible ? trText("Hide window", "隐藏主窗口") : trText("Show KMusic", "显示 KMusic")},
            {QStringLiteral("icon-name"), m_mainWindowVisible ? QStringLiteral("window-minimize") : QStringLiteral("view-restore")},
            {QStringLiteral("enabled"), true},
            {QStringLiteral("visible"), true},
        };
    case 8:
        return {
            {QStringLiteral("label"), trText("MiniPlayer", "迷你播放器")},
            {QStringLiteral("toggle-type"), QStringLiteral("checkmark")},
            {QStringLiteral("toggle-state"), m_miniPlayerVisible ? 1 : 0},
            {QStringLiteral("enabled"), true},
            {QStringLiteral("visible"), true},
        };
    case 9:
        return {
            {QStringLiteral("label"), trText("Settings…", "设置…")},
            {QStringLiteral("icon-name"), QStringLiteral("configure")},
            {QStringLiteral("enabled"), true},
            {QStringLiteral("visible"), true},
        };
    case 11:
        return {
            {QStringLiteral("label"), trText("Quit KMusic", "退出 KMusic")},
            {QStringLiteral("icon-name"), QStringLiteral("application-exit")},
            {QStringLiteral("enabled"), true},
            {QStringLiteral("visible"), true},
        };
    default:
        return {};
    }
}

DBusMenuLayoutItem SystemTrayService::buildMenuLayout(qint32 parentId, qint32 recursionDepth) const
{
    DBusMenuLayoutItem root;
    root.id = parentId;
    root.properties = menuItemProperties(parentId);
    if (parentId == 0 && recursionDepth != 0) {
        for (const qint32 id : {1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11}) {
            DBusMenuLayoutItem child;
            child.id = id;
            child.properties = menuItemProperties(id);
            root.children.append(child);
        }
    }
    return root;
}

void SystemTrayService::handleMenuEvent(qint32 id, const QString &eventId)
{
    if (eventId != QLatin1String("clicked"))
        return;
    switch (id) {
    case 3:
        m_controller->togglePlayPause();
        break;
    case 4:
        m_controller->previous();
        break;
    case 5:
        m_controller->next();
        break;
    case 7:
        emit toggleMainWindowRequested();
        break;
    case 8:
        emit toggleMiniPlayerRequested();
        break;
    case 9:
        emit openSettingsRequested();
        break;
    case 11:
        if (!m_quitting) {
            m_quitting = true;
            QMetaObject::invokeMethod(this, &SystemTrayService::quitRequested, Qt::QueuedConnection);
        }
        break;
    default:
        break;
    }
}

#include "SystemTrayService.moc"
