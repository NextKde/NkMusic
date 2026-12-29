#pragma once

#include "NetworkAccessManager.h"
#include "NeteaseCrypto.h"

#include <QHash>
#include <QJsonArray>
#include <QJsonObject>
#include <QMap>
#include <QObject>
#include <QStringList>
#include <functional>

namespace MusicProviders::Netease {

enum class CryptoMode {
    Weapi,
    Eapi,
    Xeapi,
};

struct HttpResponse {
    int status = 500;
    QJsonObject body;
    QMap<QString, QString> setCookies;
    QStringList rawSetCookies;
    bool networkError = false;
    QString errorMessage;
};

// Clean-room native Qt/OpenSSL client for KMusic's NetEase endpoints.
// Keeps session cookies strictly in memory with Qt's automatic cookie jar disabled.
class NeteaseClient final : public QObject {
    Q_OBJECT
public:
    using Callback = std::function<void(const QJsonObject &)>;
    using HttpCallback = std::function<void(const HttpResponse &)>;

    explicit NeteaseClient(QObject *parent = nullptr);
    ~NeteaseClient() override;

    void dispatch(const QString &action, const QJsonObject &params, Callback callback);
    void setSessionCookie(const QString &cookie);
    QString sessionCookie() const;
    quint64 authEpoch() const { return m_authEpoch; }
    int pendingCount() const { return m_pendingCount; }

signals:
    void sessionExpired();

private:
    void ensureXeapiKey(const QString &deviceId, std::function<void(bool ok, const QString &error)> done);
    void sendRequest(const QString &uri,
                     const QJsonObject &data,
                     CryptoMode crypto,
                     const QMap<QString, QString> &cookieInput,
                     HttpCallback callback,
                     int attempt = 1);
    void sendFormPost(const QString &url,
                      const QList<QPair<QString, QString>> &rawHeaders,
                      const QByteArray &formBody,
                      CryptoMode crypto,
                      bool decryptResponse,
                      bool captureNmtid,
                      quint64 xeapiGeneration,
                      const QString &uri,
                      const QJsonObject &data,
                      const QMap<QString, QString> &cookieInput,
                      HttpCallback callback,
                      int attempt);
    void handleActionWithResponse(const QString &action,
                                  const QJsonObject &params,
                                  quint64 requestAuthEpoch,
                                  bool dailyDiscoveryRequest,
                                  bool requestHadSession,
                                  qint64 id,
                                  Callback callback);
    void handlePlaylistTracks(const QJsonObject &params,
                              const QMap<QString, QString> &cookie,
                              quint64 requestAuthEpoch,
                              qint64 id,
                              Callback callback);
    void handlePersonal(const QJsonObject &params,
                        const QMap<QString, QString> &cookie,
                        quint64 requestAuthEpoch,
                        qint64 id,
                        Callback callback);
    void handleResolve(const QJsonObject &params,
                       const QMap<QString, QString> &cookie,
                       qint64 id,
                       Callback callback);
    void fetchSongDetailsBatched(const QStringList &ids,
                                 const QMap<QString, QString> &cookie,
                                 std::shared_ptr<QHash<QString, QJsonObject>> known,
                                 qsizetype offset,
                                 quint64 requestAuthEpoch,
                                 std::function<void(bool ok, const HttpResponse &err)> done);
    QMap<QString, QString> enrichCookie(const QMap<QString, QString> &cookie, CryptoMode crypto) const;
    void clearSnapshots();
    void emitError(Callback callback, qint64 id, const QString &category, const QString &message,
                   int code = 0, bool expired = false);
    void emitOk(Callback callback, qint64 id, const QJsonObject &body = {});

    NetworkAccessManager m_manager;
    QMap<QString, QString> m_session;
    quint64 m_authEpoch = 0;
    QString m_deviceId;
    QString m_wnmcid;
    QString m_cachedNmtid;
    int m_nmtidRetriesLeft = 3;

    XeapiPublicKey m_xeapiKey;
    QString m_xeapiSessionId;
    QByteArray m_xeapiSessionKey;
    quint64 m_xeapiGeneration = 0;
    bool m_xeapiFetching = false;
    QList<std::function<void(bool, const QString &)>> m_xeapiWaiters;

    QStringList m_playlistSnapshotOrder;
    QHash<QString, QJsonObject> m_playlistSnapshots;
    QHash<QString, QStringList> m_likedSnapshots;
    int m_pendingCount = 0;
};

} // namespace MusicProviders::Netease
