#pragma once

#include <QByteArray>
#include <QDBusArgument>
#include <QDBusVariant>
#include <QIcon>
#include <QList>
#include <QMetaType>
#include <QObject>
#include <QString>
#include <QStringList>
#include <QVariantMap>

struct SniIconPixmap {
    qint32 width = 0;
    qint32 height = 0;
    QByteArray data;
};
using SniIconPixmapList = QList<SniIconPixmap>;

struct SniToolTip {
    QString iconName;
    SniIconPixmapList iconPixmap;
    QString title;
    QString subTitle;
};

struct DBusMenuLayoutItem {
    qint32 id = 0;
    QVariantMap properties;
    QList<DBusMenuLayoutItem> children;
};

struct DBusMenuItemProps {
    qint32 id = 0;
    QVariantMap properties;
};
using DBusMenuItemPropsList = QList<DBusMenuItemProps>;

struct DBusMenuItemRemovedProps {
    qint32 id = 0;
    QStringList properties;
};
using DBusMenuItemRemovedPropsList = QList<DBusMenuItemRemovedProps>;

struct DBusMenuEvent {
    qint32 id = 0;
    QString eventId;
    QDBusVariant data;
    quint32 timestamp = 0;
};
using DBusMenuEventList = QList<DBusMenuEvent>;

Q_DECLARE_METATYPE(SniIconPixmap)
Q_DECLARE_METATYPE(SniIconPixmapList)
Q_DECLARE_METATYPE(SniToolTip)
Q_DECLARE_METATYPE(DBusMenuLayoutItem)
Q_DECLARE_METATYPE(DBusMenuItemProps)
Q_DECLARE_METATYPE(DBusMenuItemPropsList)
Q_DECLARE_METATYPE(DBusMenuItemRemovedProps)
Q_DECLARE_METATYPE(DBusMenuItemRemovedPropsList)
Q_DECLARE_METATYPE(DBusMenuEvent)
Q_DECLARE_METATYPE(DBusMenuEventList)

QDBusArgument &operator<<(QDBusArgument &arg, const SniIconPixmap &pixmap);
const QDBusArgument &operator>>(const QDBusArgument &arg, SniIconPixmap &pixmap);
QDBusArgument &operator<<(QDBusArgument &arg, const SniToolTip &tooltip);
const QDBusArgument &operator>>(const QDBusArgument &arg, SniToolTip &tooltip);
QDBusArgument &operator<<(QDBusArgument &arg, const DBusMenuLayoutItem &item);
const QDBusArgument &operator>>(const QDBusArgument &arg, DBusMenuLayoutItem &item);
QDBusArgument &operator<<(QDBusArgument &arg, const DBusMenuItemProps &props);
const QDBusArgument &operator>>(const QDBusArgument &arg, DBusMenuItemProps &props);
QDBusArgument &operator<<(QDBusArgument &arg, const DBusMenuItemRemovedProps &props);
const QDBusArgument &operator>>(const QDBusArgument &arg, DBusMenuItemRemovedProps &props);
QDBusArgument &operator<<(QDBusArgument &arg, const DBusMenuEvent &event);
const QDBusArgument &operator>>(const QDBusArgument &arg, DBusMenuEvent &event);

class MusicController;
class QDBusServiceWatcher;

class SystemTrayService : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
    Q_PROPERTY(bool registered READ registered NOTIFY registeredChanged)
    Q_PROPERTY(bool mainWindowVisible READ mainWindowVisible WRITE setMainWindowVisible NOTIFY mainWindowVisibleChanged)
    Q_PROPERTY(bool miniPlayerVisible READ miniPlayerVisible WRITE setMiniPlayerVisible NOTIFY miniPlayerVisibleChanged)

public:
    explicit SystemTrayService(MusicController *controller, QObject *parent = nullptr);
    ~SystemTrayService() override;

    static QIcon buildAppIcon();
    static SniIconPixmapList buildSniPixmaps();

    bool enabled() const { return m_enabled; }
    void setEnabled(bool enabled);

    bool registered() const { return m_registered; }

    bool mainWindowVisible() const { return m_mainWindowVisible; }
    void setMainWindowVisible(bool visible);

    bool miniPlayerVisible() const { return m_miniPlayerVisible; }
    void setMiniPlayerVisible(bool visible);

    bool chinese() const { return m_chinese; }
    Q_INVOKABLE void setChinese(bool chinese);
    Q_INVOKABLE void prepareQuit();

    quint32 menuRevision() const { return m_menuRevision; }
    void bumpMenuLayout();

    DBusMenuLayoutItem buildMenuLayout(qint32 parentId, qint32 recursionDepth) const;
    QVariantMap menuItemProperties(qint32 id) const;
    void handleMenuEvent(qint32 id, const QString &eventId);

signals:
    void enabledChanged();
    void registeredChanged();
    void mainWindowVisibleChanged();
    void miniPlayerVisibleChanged();
    void activateRequested();
    void toggleMainWindowRequested();
    void toggleMiniPlayerRequested();
    void openSettingsRequested();
    void quitRequested();

private:
    void registerObjects();
    void unregisterObjects();
    void registerWithWatcher();
    void setRegistered(bool registered);
    void notifyTrackState();
    QString trText(const char *en, const char *zh) const;

    MusicController *m_controller = nullptr;
    QDBusServiceWatcher *m_watcher = nullptr;
    QObject *m_sniHost = nullptr;
    QObject *m_menuHost = nullptr;
    QObject *m_sniAdaptor = nullptr;
    QObject *m_menuAdaptor = nullptr;
    QString m_serviceName;
    SniIconPixmapList m_iconPixmaps;
    bool m_enabled = true;
    bool m_quitting = false;
    bool m_objectsRegistered = false;
    bool m_serviceRegistered = false;
    bool m_registered = false;
    bool m_mainWindowVisible = true;
    bool m_miniPlayerVisible = false;
    bool m_chinese = false;
    quint32 m_menuRevision = 1;
};
