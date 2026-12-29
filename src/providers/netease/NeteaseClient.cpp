#include "NeteaseClient.h"

#include <QDateTime>
#include <QJsonDocument>
#include <QNetworkCookie>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QPointer>
#include <QRandomGenerator>
#include <QSet>
#include <QSysInfo>
#include <QTimer>
#include <QUrl>
#include <memory>

namespace MusicProviders::Netease {
namespace {

constexpr char kDomain[] = "https://music.163.com";
constexpr char kApiDomain[] = "https://interface.music.163.com";
constexpr char kEapiDomain[] = "https://interfacepc.music.163.com";
constexpr char kXeapiDomain[] = "https://interface3.music.163.com";

constexpr char kUaWeapiPc[] =
    "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36 Edg/124.0.0.0";
constexpr char kUaApiAndroid[] =
    "NeteaseMusic/9.5.61.260802021928(9005061);Dalvik/2.1.0 (Linux; U; Android 12; HBN-AL00 Build/cd737a2.0)";
constexpr char kUaApiIphone[] =
    "NeteaseMusic 9.0.90/5038 (iPhone; iOS 16.2; zh_CN)";
constexpr char kUaOsx[] =
    "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36";

constexpr int kMaxPending = 16;
constexpr int kRequestTimeoutMs = 8000;
constexpr int kMaxAttempts = 3;
constexpr qsizetype kMaxResponseBytes = 8 * 1024 * 1024;
constexpr int kMaxPlaylistSnapshots = 5;

bool isSpecialStatusCode(int code) {
    switch (code) {
    case 201:
    case 302:
    case 400:
    case 502:
    case 800:
    case 801:
    case 802:
    case 803:
        return true;
    default:
        return false;
    }
}

QString generateWnmcid() {
    QString prefix;
    prefix.reserve(6);
    auto *rng = QRandomGenerator::global();
    for (int i = 0; i < 6; ++i)
        prefix.append(QLatin1Char('a' + rng->bounded(26)));
    return QStringLiteral("%1.%2.01.0").arg(prefix).arg(QDateTime::currentMSecsSinceEpoch());
}

QString generateRequestId() {
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    const int rand4 = QRandomGenerator::global()->bounded(1000);
    return QStringLiteral("%1_%2").arg(now).arg(rand4, 4, 10, QLatin1Char('0'));
}

QString generateNonce16() {
    QString out;
    out.reserve(16);
    auto *rng = QRandomGenerator::global();
    for (int i = 0; i < 16; ++i)
        out.append(QLatin1Char('0' + rng->bounded(10)));
    return out;
}

QString rawCookieString(const QMap<QString, QString> &cookies) {
    QStringList parts;
    parts.reserve(cookies.size());
    for (auto it = cookies.cbegin(); it != cookies.cend(); ++it)
        parts.append(it.key() + QLatin1Char('=') + it.value());
    return parts.join(QStringLiteral("; "));
}

struct OsProfile {
    const char *os;
    const char *appver;
    const char *osver;
    const char *channel;
};

OsProfile osProfileFor(const QString &key) {
    if (key == QLatin1String("pc"))
        return {"pc", "3.1.29.205117", "Microsoft-Windows-10-Professional-build-19045-64bit", "netease"};
    if (key == QLatin1String("android"))
        return {"android", "8.20.20.231215173437", "14", "xiaomi"};
    if (key == QLatin1String("iphone") || key == QLatin1String("ios"))
        return {"iPhone OS", "9.0.90", "16.2", "distribution"};
    if (key == QLatin1String("osx"))
        return {"osx", "3.1.10.5100", "15.5", "netease"};
    return {"linux", "1.2.1.0428", "Deepin 20.9", "netease"};
}

QString hostOsKey() {
#if defined(Q_OS_MACOS)
    return QStringLiteral("osx");
#elif defined(Q_OS_WIN)
    return QStringLiteral("pc");
#else
    return QStringLiteral("linux");
#endif
}

QString hostOsVersion() {
    return QStringLiteral("%1 %2").arg(QSysInfo::kernelType(), QSysInfo::kernelVersion());
}

QString sanitizedNumericIds(const QString &raw) {
    QStringList clean;
    for (const QString &part : raw.split(',')) {
        const QString trimmed = part.trimmed();
        bool ok = false;
        const qlonglong id = trimmed.toLongLong(&ok);
        if (ok && id > 0) clean.append(QString::number(id));
    }
    return clean.join(',');
}

QString detailPayloadForIds(const QString &rawIds) {
    QStringList entries;
    for (const QString &part : rawIds.split(',')) {
        const QString trimmed = part.trimmed();
        bool ok = false;
        const qlonglong id = trimmed.toLongLong(&ok);
        if (ok && id > 0)
            entries.append(QStringLiteral("{\"id\":%1}").arg(id));
    }
    return QLatin1Char('[') + entries.join(',') + QLatin1Char(']');
}

QString joinArtists(const QJsonArray &artists) {
    QStringList names;
    for (const auto &v : artists) {
        const QString name = v.toObject().value(QStringLiteral("name")).toString();
        if (!name.isEmpty()) names.append(name);
    }
    return names.join(QStringLiteral(" / "));
}

QString joinStrings(const QJsonArray &list) {
    QStringList values;
    for (const auto &v : list) {
        const QString s = v.toString();
        if (!s.isEmpty()) values.append(s);
    }
    return values.join(QStringLiteral(" / "));
}

QJsonObject personalRow(const QJsonObject &item, const QString &kind) {
    const QString id = item.value(QStringLiteral("id")).toVariant().toString();
    QString artist;
    if (kind == QLatin1String("playlist"))
        artist = item.value(QStringLiteral("creator")).toObject().value(QStringLiteral("nickname")).toString();
    else if (kind == QLatin1String("artist"))
        artist = joinStrings(item.value(QStringLiteral("alias")).toArray());
    else
        artist = joinArtists(item.value(QStringLiteral("artists")).toArray());

    QString artwork = item.value(QStringLiteral("coverImgUrl")).toString();
    if (artwork.isEmpty()) artwork = item.value(QStringLiteral("picUrl")).toString();
    if (artwork.isEmpty()) artwork = item.value(QStringLiteral("img1v1Url")).toString();

    qint64 totalCount = item.value(QStringLiteral("trackCount")).toVariant().toLongLong();
    if (totalCount == 0) totalCount = item.value(QStringLiteral("size")).toVariant().toLongLong();
    if (totalCount == 0) totalCount = item.value(QStringLiteral("musicSize")).toVariant().toLongLong();

    return QJsonObject{
        {QStringLiteral("providerId"), id},
        {QStringLiteral("kind"), kind},
        {QStringLiteral("title"), item.value(QStringLiteral("name")).toString()},
        {QStringLiteral("artist"), artist},
        {QStringLiteral("artwork"), artwork},
        {QStringLiteral("description"), item.value(QStringLiteral("description")).toString()},
        {QStringLiteral("totalCount"), static_cast<double>(totalCount)},
        {QStringLiteral("source"), QStringLiteral("NetEase")},
    };
}

QJsonArray validRows(const QJsonArray &rows) {
    QJsonArray out;
    for (const auto &v : rows) {
        const auto obj = v.toObject();
        const QString id = obj.value(QStringLiteral("providerId")).toString();
        const QString title = obj.value(QStringLiteral("title")).toString();
        if (!id.isEmpty() && id != QLatin1String("0") && !title.isEmpty())
            out.append(obj);
    }
    return out;
}

QJsonObject buildPageMeta(int offset, int rawCount, const QJsonObject &body, const QString &scopeLabel, bool *emptyBeforeEnd) {
    if (emptyBeforeEnd) *emptyBeforeEnd = false;
    const int nextOffset = offset + rawCount;
    double total = -1;
    if (body.contains(QStringLiteral("count")) && !body.value(QStringLiteral("count")).isNull()) {
        bool ok = false;
        const double parsed = body.value(QStringLiteral("count")).toVariant().toDouble(&ok);
        if (ok) total = parsed;
    }
    bool more = false;
    if (body.contains(QStringLiteral("hasMore")) && body.value(QStringLiteral("hasMore")).isBool())
        more = body.value(QStringLiteral("hasMore")).toBool();
    else if (body.contains(QStringLiteral("more")) && body.value(QStringLiteral("more")).isBool())
        more = body.value(QStringLiteral("more")).toBool();
    else if (total >= 0)
        more = nextOffset < total;
    else
        more = rawCount >= 50;

    if (more && rawCount == 0 && emptyBeforeEnd) *emptyBeforeEnd = true;

    return QJsonObject{
        {QStringLiteral("nextOffset"), nextOffset},
        {QStringLiteral("more"), more},
        {QStringLiteral("total"), total},
        {QStringLiteral("scopeLabel"), scopeLabel},
    };
}

QString jsonValueToFormString(const QJsonValue &val) {
    if (val.isBool()) return val.toBool() ? QStringLiteral("true") : QStringLiteral("false");
    if (val.isDouble()) {
        const double d = val.toDouble();
        if (static_cast<double>(static_cast<qint64>(d)) == d)
            return QString::number(static_cast<qint64>(d));
        return QString::number(d);
    }
    if (val.isString()) return val.toString();
    if (val.isNull() || val.isUndefined()) return {};
    if (val.isObject())
        return QString::fromUtf8(QJsonDocument(val.toObject()).toJson(QJsonDocument::Compact));
    if (val.isArray())
        return QString::fromUtf8(QJsonDocument(val.toArray()).toJson(QJsonDocument::Compact));
    return val.toVariant().toString();
}

void applyManualCookieMode(QNetworkRequest &request) {
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
    request.setAttribute(QNetworkRequest::CookieLoadControlAttribute, QNetworkRequest::Manual);
    request.setAttribute(QNetworkRequest::CookieSaveControlAttribute, QNetworkRequest::Manual);
    request.setTransferTimeout(kRequestTimeoutMs);
}

QString failureCategory(int status, bool networkErr) {
    if (status == 301 || status == 401 || status == -460) return QStringLiteral("auth");
    if (networkErr || status == 502 || status == 0) return QStringLiteral("network");
    return QStringLiteral("provider");
}

QString extractFailureMessage(const HttpResponse &resp) {
    if (resp.status == 301 || resp.status == 401 || resp.status == -460)
        return QStringLiteral("NetEase login is required or expired");
    if (resp.networkError || resp.status == 0)
        return QStringLiteral("Network request failed; check your connection and retry");
    return QStringLiteral("NetEase request failed; retry or check your account");
}

} // namespace

NeteaseClient::NeteaseClient(QObject *parent)
    : QObject(parent),
      m_manager(this),
      m_deviceId(QString::fromLatin1(randomBytes(26).toHex().toUpper())),
      m_wnmcid(generateWnmcid()) {}

NeteaseClient::~NeteaseClient() = default;

void NeteaseClient::setSessionCookie(const QString &cookie) {
    ++m_authEpoch;
    clearSnapshots();
    m_session = parseCookies(cookie);
}

QString NeteaseClient::sessionCookie() const {
    return rawCookieString(m_session);
}

void NeteaseClient::clearSnapshots() {
    m_playlistSnapshotOrder.clear();
    m_playlistSnapshots.clear();
    m_likedSnapshots.clear();
}

QMap<QString, QString> NeteaseClient::enrichCookie(const QMap<QString, QString> &cookie, CryptoMode crypto) const {
    QMap<QString, QString> processed = cookie;
    const QString ntesNuid = processed.value(QStringLiteral("_ntes_nuid")).isEmpty()
        ? QString::fromLatin1(randomBytes(16).toHex())
        : processed.value(QStringLiteral("_ntes_nuid"));
    const QString requestedOs = processed.value(QStringLiteral("os"));
    const QString osKey = requestedOs.isEmpty() ? hostOsKey() : requestedOs;
    const OsProfile profile = osProfileFor(osKey);
    const QString osver = !processed.value(QStringLiteral("osver")).isEmpty()
        ? processed.value(QStringLiteral("osver"))
        : (!requestedOs.isEmpty() ? QString::fromLatin1(profile.osver) : hostOsVersion());

    processed.insert(QStringLiteral("__remember_me"), QStringLiteral("true"));
    processed.insert(QStringLiteral("ntes_kaola_ad"), QStringLiteral("1"));
    processed.insert(QStringLiteral("_ntes_nuid"), ntesNuid);
    if (processed.value(QStringLiteral("_ntes_nnid")).isEmpty()) {
        processed.insert(QStringLiteral("_ntes_nnid"),
            QStringLiteral("%1,%2").arg(ntesNuid).arg(QDateTime::currentMSecsSinceEpoch()));
    }
    if (processed.value(QStringLiteral("WNMCID")).isEmpty())
        processed.insert(QStringLiteral("WNMCID"), m_wnmcid);
    if (processed.value(QStringLiteral("WEVNSM")).isEmpty())
        processed.insert(QStringLiteral("WEVNSM"), QStringLiteral("1.0.0"));
    processed.insert(QStringLiteral("osver"), osver);
    if (processed.value(QStringLiteral("deviceId")).isEmpty())
        processed.insert(QStringLiteral("deviceId"), m_deviceId);
    if (processed.value(QStringLiteral("os")).isEmpty())
        processed.insert(QStringLiteral("os"), QString::fromLatin1(profile.os));
    if (processed.value(QStringLiteral("channel")).isEmpty())
        processed.insert(QStringLiteral("channel"), QString::fromLatin1(profile.channel));
    if (processed.value(QStringLiteral("appver")).isEmpty())
        processed.insert(QStringLiteral("appver"), QString::fromLatin1(profile.appver));

    if (!cookie.value(QStringLiteral("NMTID")).isEmpty()) {
        processed.insert(QStringLiteral("NMTID"), cookie.value(QStringLiteral("NMTID")));
    } else if (!m_cachedNmtid.isEmpty()) {
        processed.insert(QStringLiteral("NMTID"), m_cachedNmtid);
    } else if (m_nmtidRetriesLeft <= 0 || crypto != CryptoMode::Eapi) {
        processed.insert(QStringLiteral("NMTID"),
            QStringLiteral("00O") + QString::fromLatin1(randomBytes(19).toHex()));
    }

    if (processed.value(QStringLiteral("MUSIC_U")).isEmpty() && processed.value(QStringLiteral("MUSIC_A")).isEmpty())
        processed.remove(QStringLiteral("MUSIC_A"));

    return processed;
}

void NeteaseClient::ensureXeapiKey(const QString &deviceId, std::function<void(bool ok, const QString &error)> done) {
    if (m_xeapiKey.valid()) {
        done(true, {});
        return;
    }
    m_xeapiWaiters.append(std::move(done));
    if (m_xeapiFetching) return;
    m_xeapiFetching = true;

    const quint64 generation = m_xeapiGeneration;
    const QString nonce = generateNonce16();
    const QString timestamp = QString::number(QDateTime::currentMSecsSinceEpoch());
    const QByteArray signature = xeapiSign(timestamp, nonce);

    QList<QPair<QString, QString>> form{
        {QStringLiteral("appVersion"), QStringLiteral("9.5.61")},
        {QStringLiteral("currentKeyVersion"), m_xeapiKey.version},
        {QStringLiteral("deviceId"), deviceId},
        {QStringLiteral("nonce"), nonce},
        {QStringLiteral("os"), QStringLiteral("android")},
        {QStringLiteral("requestType"), QStringLiteral("active")},
        {QStringLiteral("signature"), QString::fromLatin1(signature)},
        {QStringLiteral("t1"), {}},
        {QStringLiteral("t2"), {}},
        {QStringLiteral("timestamp"), timestamp},
        {QStringLiteral("uid"), {}},
    };

    QNetworkRequest req(QUrl(QString::fromLatin1(kApiDomain) + QStringLiteral("/api/bsr/sk/get")));
    applyManualCookieMode(req);
    req.setRawHeader("User-Agent", kUaApiAndroid);
    req.setRawHeader("Content-Type", "application/x-www-form-urlencoded");
    if (!deviceId.isEmpty())
        req.setRawHeader("Cookie", QByteArray("deviceId=") + QUrl::toPercentEncoding(deviceId));

    auto *reply = m_manager.post(req, formUrlEncode(form));
    auto body = std::make_shared<QByteArray>();
    auto oversized = std::make_shared<bool>(false);
    QPointer<NeteaseClient> self(this);

    connect(reply, &QIODevice::readyRead, this, [reply, body, oversized] {
        body->append(reply->read(kMaxResponseBytes + 1 - body->size()));
        if (body->size() > kMaxResponseBytes) { *oversized = true; reply->abort(); }
    });
    connect(reply, &QNetworkReply::finished, this, [self, reply, body, oversized, nonce, generation] {
        if (!*oversized) body->append(reply->read(kMaxResponseBytes + 1 - body->size()));
        const auto netErr = reply->error();
        reply->deleteLater();
        if (!self) return;

        self->m_xeapiFetching = false;
        auto waiters = std::exchange(self->m_xeapiWaiters, {});

        if (netErr != QNetworkReply::NoError || *oversized) {
            for (const auto &w : waiters) w(false, QStringLiteral("xeapi public key request failed"));
            return;
        }
        const auto json = QJsonDocument::fromJson(*body).object();
        const auto payload = json.value(QStringLiteral("data")).toObject();
        const QString encData = payload.value(QStringLiteral("encryptedData")).toString();
        const QString sig = payload.value(QStringLiteral("signature")).toString();
        const QJsonValue tsVal = payload.value(QStringLiteral("timestamp"));
        const QString ts = tsVal.isDouble() ? QString::number(tsVal.toInteger()) : tsVal.toString();
        if (json.value(QStringLiteral("code")).toInt() != 200 || encData.isEmpty()) {
            for (const auto &w : waiters) w(false, QStringLiteral("xeapi public key request failed"));
            return;
        }
        if (sig.isEmpty() || QString::fromLatin1(xeapiSign(ts, nonce)) != sig) {
            for (const auto &w : waiters) w(false, QStringLiteral("xeapi public key response signature mismatch"));
            return;
        }
        bool ok = false;
        const XeapiPublicKey key = xeapiDecryptPublicKey(encData, &ok);
        if (!ok || !key.valid()) {
            for (const auto &w : waiters) w(false, QStringLiteral("xeapi public key response missing sk"));
            return;
        }
        if (generation == self->m_xeapiGeneration)
            self->m_xeapiKey = key;
        for (const auto &w : waiters) w(true, {});
    });
}

void NeteaseClient::sendRequest(const QString &uri,
                                const QJsonObject &data,
                                CryptoMode crypto,
                                const QMap<QString, QString> &cookieInput,
                                HttpCallback callback,
                                int attempt) {
    QMap<QString, QString> cookie = enrichCookie(cookieInput, crypto);
    const QString csrfToken = cookie.value(QStringLiteral("__csrf"));

    QJsonObject payload = data;
    payload.insert(QStringLiteral("e_r"), false);

    QList<QPair<QString, QString>> headers;
    QString url;
    QByteArray formBody;
    bool decryptResponse = false;
    bool captureNmtid = false;
    quint64 xeapiGeneration = m_xeapiGeneration;

    if (crypto == CryptoMode::Weapi) {
        headers.append({QStringLiteral("Cookie"), formatCookies(cookie)});
        headers.append({QStringLiteral("Referer"), QString::fromLatin1(kDomain)});
        headers.append({QStringLiteral("User-Agent"), QString::fromLatin1(kUaWeapiPc)});
        payload.insert(QStringLiteral("csrf_token"), csrfToken);
        const QByteArray json = QJsonDocument(payload).toJson(QJsonDocument::Compact);
        const WeapiPayload enc = weapiEncrypt(json);
        if (!enc.ok) {
            HttpResponse r; r.status = 500; r.networkError = true; r.errorMessage = QStringLiteral("weapi encryption failed");
            callback(r); return;
        }
        formBody = formUrlEncode({
            {QStringLiteral("params"), QString::fromLatin1(enc.params)},
            {QStringLiteral("encSecKey"), QString::fromLatin1(enc.encSecKey)},
        });
        url = QString::fromLatin1(kDomain) + QStringLiteral("/weapi/") + uri.mid(5);
    } else if (crypto == CryptoMode::Eapi) {
        QJsonObject eapiHeader{
            {QStringLiteral("osver"), cookie.value(QStringLiteral("osver"))},
            {QStringLiteral("deviceId"), cookie.value(QStringLiteral("deviceId"))},
            {QStringLiteral("os"), cookie.value(QStringLiteral("os"))},
            {QStringLiteral("appver"), cookie.value(QStringLiteral("appver"))},
            {QStringLiteral("versioncode"), cookie.value(QStringLiteral("versioncode"), QStringLiteral("140"))},
            {QStringLiteral("mobilename"), cookie.value(QStringLiteral("mobilename"))},
            {QStringLiteral("buildver"), cookie.value(QStringLiteral("buildver"), QString::number(QDateTime::currentSecsSinceEpoch()))},
            {QStringLiteral("resolution"), cookie.value(QStringLiteral("resolution"), QStringLiteral("1920x1080"))},
            {QStringLiteral("__csrf"), csrfToken},
            {QStringLiteral("channel"), cookie.value(QStringLiteral("channel"))},
            {QStringLiteral("requestId"), generateRequestId()},
        };
        if (!cookie.value(QStringLiteral("MUSIC_U")).isEmpty())
            eapiHeader.insert(QStringLiteral("MUSIC_U"), cookie.value(QStringLiteral("MUSIC_U")));
        if (!cookie.value(QStringLiteral("MUSIC_A")).isEmpty())
            eapiHeader.insert(QStringLiteral("MUSIC_A"), cookie.value(QStringLiteral("MUSIC_A")));
        if (!cookie.value(QStringLiteral("NMTID")).isEmpty())
            eapiHeader.insert(QStringLiteral("NMTID"), cookie.value(QStringLiteral("NMTID")));

        QMap<QString, QString> headerCookies;
        for (auto it = eapiHeader.constBegin(); it != eapiHeader.constEnd(); ++it)
            headerCookies.insert(it.key(), it.value().toString());
        headers.append({QStringLiteral("Cookie"), formatCookies(headerCookies)});
        headers.append({QStringLiteral("User-Agent"),
            cookie.value(QStringLiteral("os")) == QLatin1String("osx")
                ? QString::fromLatin1(kUaOsx) : QString::fromLatin1(kUaApiIphone)});

        payload.insert(QStringLiteral("header"), eapiHeader);
        const QByteArray json = QJsonDocument(payload).toJson(QJsonDocument::Compact);
        const EapiPayload enc = eapiEncrypt(uri, json);
        if (!enc.ok) {
            HttpResponse r; r.status = 500; r.networkError = true; r.errorMessage = QStringLiteral("eapi encryption failed");
            callback(r); return;
        }
        formBody = formUrlEncode({{QStringLiteral("params"), QString::fromLatin1(enc.params)}});
        url = QString::fromLatin1(kEapiDomain) + QStringLiteral("/eapi/") + uri.mid(5);
        captureNmtid = (m_cachedNmtid.isEmpty() && m_nmtidRetriesLeft > 0 && !cookieInput.contains(QStringLiteral("NMTID")));
    } else {
        // xeapi: ensure public key is fetched before building envelope.
        QPointer<NeteaseClient> self(this);
        ensureXeapiKey(cookie.value(QStringLiteral("deviceId")),
            [self, uri, data, cookie, cookieInput, callback, attempt](bool ok, const QString &err) {
                if (!self) return;
                if (!ok) {
                    HttpResponse r; r.status = 502; r.networkError = true; r.errorMessage = err;
                    callback(r); return;
                }
                const QString xeapiOs = cookie.value(QStringLiteral("os")) == QLatin1String("android")
                    ? QStringLiteral("android") : QStringLiteral("android");
                const QString xeapiAppver = (cookie.value(QStringLiteral("os")) == QLatin1String("android")
                    && !cookie.value(QStringLiteral("appver")).isEmpty())
                    ? cookie.value(QStringLiteral("appver")) : QStringLiteral("9.1.65");
                const QString xeapiOsver = (cookie.value(QStringLiteral("os")) == QLatin1String("android")
                    && !cookie.value(QStringLiteral("osver")).isEmpty())
                    ? cookie.value(QStringLiteral("osver")) : QStringLiteral("16");
                const QString xeapiBuildver = !cookie.value(QStringLiteral("buildver")).isEmpty()
                    ? cookie.value(QStringLiteral("buildver"))
                    : QString::number(QDateTime::currentSecsSinceEpoch());
                const QString sDeviceId = !cookie.value(QStringLiteral("sDeviceId")).isEmpty()
                    ? cookie.value(QStringLiteral("sDeviceId")) : cookie.value(QStringLiteral("deviceId"));

                QMap<QString, QString> xCookie = cookie;
                xCookie.insert(QStringLiteral("os"), xeapiOs);
                xCookie.insert(QStringLiteral("osver"), xeapiOsver);
                xCookie.insert(QStringLiteral("appver"), xeapiAppver);
                xCookie.insert(QStringLiteral("buildver"), xeapiBuildver);
                xCookie.insert(QStringLiteral("sDeviceId"), sDeviceId);

                QList<QPair<QString, QString>> xHeaders{
                    {QStringLiteral("Cookie"), formatCookies(xCookie)},
                    {QStringLiteral("User-Agent"), QString::fromLatin1(kUaApiAndroid)},
                    {QStringLiteral("X-Client-Enc-State"), QStringLiteral("ENCRYPTED")},
                    {QStringLiteral("x-aeapi"), QStringLiteral("true")},
                    {QStringLiteral("x-deviceid"), cookie.value(QStringLiteral("deviceId"))},
                    {QStringLiteral("x-os"), xeapiOs},
                    {QStringLiteral("x-osver"), xeapiOsver},
                    {QStringLiteral("x-appver"), xeapiAppver},
                    {QStringLiteral("x-sdeviceid"), sDeviceId},
                    {QStringLiteral("x-buildver"), xeapiBuildver},
                };
                if (!cookie.value(QStringLiteral("MUSIC_U")).isEmpty())
                    xHeaders.append({QStringLiteral("x-music-u"), cookie.value(QStringLiteral("MUSIC_U"))});

                QList<QPair<QString, QString>> formData;
                for (auto it = data.constBegin(); it != data.constEnd(); ++it)
                    formData.append({it.key(), jsonValueToFormString(it.value())});

                XeapiOptions opts;
                opts.publicKeyState = self->m_xeapiKey;
                opts.sessionId = self->m_xeapiSessionId;
                opts.sessionKey = self->m_xeapiSessionKey;
                opts.os = xeapiOs;

                const XeapiPayload enc = xeapiEncrypt(uri, formData, opts);
                if (!enc.ok) {
                    HttpResponse r; r.status = 500; r.networkError = true; r.errorMessage = QStringLiteral("xeapi encryption failed");
                    callback(r); return;
                }
                const QByteArray xBody = formUrlEncode({
                    {QStringLiteral("C"), QString::fromLatin1(enc.c)},
                    {QStringLiteral("S"), QString::fromLatin1(enc.s)},
                    {QStringLiteral("R"), QString::fromLatin1(enc.r)},
                });
                const QString xUrl = QString::fromLatin1(kXeapiDomain) + QStringLiteral("/xeapi/") + uri.mid(5);
                self->sendFormPost(xUrl, xHeaders, xBody, CryptoMode::Xeapi, true, false,
                    self->m_xeapiGeneration, uri, data, cookieInput, std::move(callback), attempt);
            });
        return;
    }

    sendFormPost(url, headers, formBody, crypto, decryptResponse, captureNmtid,
                 xeapiGeneration, uri, data, cookieInput, std::move(callback), attempt);
}

void NeteaseClient::sendFormPost(const QString &url,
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
                                 int attempt) {
    QNetworkRequest req((QUrl(url)));
    applyManualCookieMode(req);
    req.setRawHeader("Content-Type", "application/x-www-form-urlencoded");
    for (const auto &h : rawHeaders)
        req.setRawHeader(h.first.toLatin1(), h.second.toUtf8());

    auto *reply = m_manager.post(req, formBody);
    auto body = std::make_shared<QByteArray>();
    auto oversized = std::make_shared<bool>(false);
    QPointer<NeteaseClient> self(this);

    connect(reply, &QIODevice::readyRead, this, [reply, body, oversized] {
        body->append(reply->read(kMaxResponseBytes + 1 - body->size()));
        if (body->size() > kMaxResponseBytes) { *oversized = true; reply->abort(); }
    });
    connect(reply, &QNetworkReply::finished, this,
        [self, reply, body, oversized, crypto, decryptResponse, captureNmtid, xeapiGeneration,
         uri, data, cookieInput, callback = std::move(callback), attempt]() mutable {
            if (!*oversized) body->append(reply->read(kMaxResponseBytes + 1 - body->size()));
            const auto netErr = reply->error();
            const int httpStatus = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
            const auto cookieList = reply->header(QNetworkRequest::SetCookieHeader).value<QList<QNetworkCookie>>();
            const QString ssid = QString::fromLatin1(reply->rawHeader("x-encr-ssid"));
            const QString sskey = QString::fromLatin1(reply->rawHeader("x-encr-sskey"));
            const QString errStr = reply->errorString();
            reply->deleteLater();
            if (!self) return;

            if (netErr != QNetworkReply::NoError && httpStatus == 0 && !*oversized) {
                if (attempt < kMaxAttempts) {
                    QTimer::singleShot(attempt * 200, self,
                        [self, uri, data, crypto, cookieInput, cb = std::move(callback), attempt]() mutable {
                            if (!self) return;
                            self->sendRequest(uri, data, crypto, cookieInput, std::move(cb), attempt + 1);
                        });
                    return;
                }
                HttpResponse resp;
                resp.status = 502;
                resp.networkError = true;
                resp.errorMessage = errStr;
                callback(resp);
                return;
            }

            HttpResponse resp;
            for (const auto &c : cookieList) {
                const QString name = QString::fromUtf8(c.name());
                const QString val = QString::fromUtf8(c.value());
                resp.setCookies.insert(name, val);
                resp.rawSetCookies.append(QString::fromUtf8(c.toRawForm()));
                if (captureNmtid && name == QLatin1String("NMTID") && !val.isEmpty())
                    self->m_cachedNmtid = val;
            }
            if (captureNmtid && self->m_nmtidRetriesLeft > 0)
                --self->m_nmtidRetriesLeft;

            if (crypto == CryptoMode::Xeapi && !ssid.isEmpty() && !sskey.isEmpty()
                && xeapiGeneration == self->m_xeapiGeneration) {
                self->m_xeapiSessionId = ssid;
                self->m_xeapiSessionKey = sskey.toUtf8();
            }

            if (*oversized) {
                resp.status = 502;
                resp.errorMessage = QStringLiteral("Response exceeded size limit");
                callback(resp);
                return;
            }

            bool ok = false;
            QJsonObject parsed;
            if (decryptResponse) {
                parsed = xeapiDecryptResponse(*body, &ok);
            } else {
                QJsonParseError jerr;
                const QJsonDocument doc = QJsonDocument::fromJson(*body, &jerr);
                if (jerr.error == QJsonParseError::NoError && doc.isObject()) {
                    parsed = doc.object();
                    ok = true;
                }
            }
            if (!ok) {
                resp.status = httpStatus >= 400 ? httpStatus : 502;
                resp.body = QJsonObject{{QStringLiteral("code"), resp.status}, {QStringLiteral("msg"), QStringLiteral("Invalid response")}};
                callback(resp);
                return;
            }

            if (parsed.contains(QStringLiteral("code")))
                parsed.insert(QStringLiteral("code"), parsed.value(QStringLiteral("code")).toVariant().toInt());
            resp.body = parsed;
            const int bodyCode = parsed.contains(QStringLiteral("code"))
                ? parsed.value(QStringLiteral("code")).toInt() : httpStatus;
            resp.status = (bodyCode > 100 && bodyCode < 600) ? bodyCode : (isSpecialStatusCode(bodyCode) ? 200 : 400);
            if (isSpecialStatusCode(bodyCode))
                resp.status = 200;
            callback(resp);
        });
}

void NeteaseClient::emitError(Callback callback, qint64 id, const QString &category,
                              const QString &message, int code, bool expired) {
    if (m_pendingCount > 0) --m_pendingCount;
    QJsonObject obj{
        {QStringLiteral("id"), id},
        {QStringLiteral("ok"), false},
        {QStringLiteral("category"), category},
        {QStringLiteral("message"), message},
    };
    if (code != 0) obj.insert(QStringLiteral("code"), code);
    if (expired) obj.insert(QStringLiteral("sessionExpired"), true);
    if (expired) emit sessionExpired();
    callback(obj);
}

void NeteaseClient::emitOk(Callback callback, qint64 id, const QJsonObject &body) {
    if (m_pendingCount > 0) --m_pendingCount;
    QJsonObject obj{
        {QStringLiteral("id"), id},
        {QStringLiteral("ok"), true},
    };
    if (!body.isEmpty()) obj.insert(QStringLiteral("body"), body);
    callback(obj);
}

void NeteaseClient::dispatch(const QString &action, const QJsonObject &params, Callback callback) {
    const qint64 id = 0;
    if (action == QLatin1String("sessionRestore")) {
        setSessionCookie(params.value(QStringLiteral("cookie")).toString());
        callback(QJsonObject{{QStringLiteral("id"), id}, {QStringLiteral("ok"), true}});
        return;
    }

    if (m_pendingCount >= kMaxPending) {
        callback(QJsonObject{
            {QStringLiteral("id"), id},
            {QStringLiteral("ok"), false},
            {QStringLiteral("message"), tr("Too many pending requests; wait and retry.")},
        });
        return;
    }
    ++m_pendingCount;

    const quint64 requestAuthEpoch = m_authEpoch;
    const QMap<QString, QString> sessionCopy = m_session;
    const bool requestHadSession = !sessionCopy.value(QStringLiteral("MUSIC_U")).isEmpty();

    if (action == QLatin1String("logout")) {
        ++m_authEpoch;
        clearSnapshots();
        m_session.clear();
        sendRequest(QStringLiteral("/api/logout"), {}, CryptoMode::Eapi, sessionCopy,
            [this, id, callback](const HttpResponse &) { emitOk(callback, id); });
        return;
    }

    const bool dailyDiscovery = (action == QLatin1String("discoveryDailySongs")
                                 || action == QLatin1String("discoveryDailyPlaylists"));
    const bool publicDiscovery = (action == QLatin1String("discoveryPlaylists")
                                  || action == QLatin1String("discoveryNewSongs")
                                  || action == QLatin1String("discoveryCharts")
                                  || action == QLatin1String("newAlbums"));

    if (dailyDiscovery && !requestHadSession) {
        emitError(callback, id, QStringLiteral("auth"),
                  QStringLiteral("Sign in to NetEase for daily recommendations"));
        return;
    }

    if (action == QLatin1String("qrKey")) {
        sendRequest(QStringLiteral("/api/login/qrcode/unikey"),
            QJsonObject{{QStringLiteral("type"), 3}}, CryptoMode::Eapi, sessionCopy,
            [this, id, callback](const HttpResponse &resp) {
                if (resp.status != 200) {
                    emitError(callback, id, failureCategory(resp.status, resp.networkError),
                              extractFailureMessage(resp), resp.status);
                    return;
                }
                const QString key = resp.body.value(QStringLiteral("unikey")).toString();
                if (key.isEmpty()) {
                    emitError(callback, id, QStringLiteral("provider"),
                              QStringLiteral("NetEase did not return a login key"));
                    return;
                }
                emitOk(callback, id, QJsonObject{{QStringLiteral("key"), key}});
            });
        return;
    }

    if (action == QLatin1String("qrCheck")) {
        sendRequest(QStringLiteral("/api/login/qrcode/client/login"),
            QJsonObject{{QStringLiteral("key"), params.value(QStringLiteral("key"))}, {QStringLiteral("type"), 3}},
            CryptoMode::Eapi, sessionCopy,
            [this, id, requestAuthEpoch, callback](const HttpResponse &resp) {
                if (requestAuthEpoch != m_authEpoch) {
                    emitError(callback, id, QStringLiteral("cancelled"), QStringLiteral("Login cancelled"));
                    return;
                }
                if (resp.status != 200) {
                    emitError(callback, id, failureCategory(resp.status, resp.networkError),
                              extractFailureMessage(resp), resp.status);
                    return;
                }
                const int code = resp.body.value(QStringLiteral("code")).toInt();
                QJsonObject out{{QStringLiteral("code"), code}};
                if (code == 803) {
                    for (auto it = resp.setCookies.cbegin(); it != resp.setCookies.cend(); ++it)
                        m_session.insert(it.key(), it.value());
                    if (m_session.value(QStringLiteral("MUSIC_U")).isEmpty()) {
                        emitError(callback, id, QStringLiteral("provider"),
                                  QStringLiteral("Login confirmed without an account session"));
                        return;
                    }
                    out.insert(QStringLiteral("sessionCookie"), rawCookieString(m_session));
                }
                emitOk(callback, id, out);
            });
        return;
    }

    if (action == QLatin1String("accountStatus")) {
        sendRequest(QStringLiteral("/api/w/nuser/account/get"), {}, CryptoMode::Weapi, sessionCopy,
            [this, id, requestHadSession, requestAuthEpoch, callback](const HttpResponse &resp) {
                if (resp.status != 200) {
                    const int code = resp.body.value(QStringLiteral("code")).toInt(resp.status);
                    const bool expired = requestHadSession && requestAuthEpoch == m_authEpoch && (code == 301 || code == 401);
                    emitError(callback, id, failureCategory(code, resp.networkError),
                              extractFailureMessage(resp), code, expired);
                    return;
                }
                const QJsonObject profile = resp.body.value(QStringLiteral("profile")).toObject();
                const QJsonObject account = resp.body.value(QStringLiteral("account")).toObject();
                const bool authenticated = !account.value(QStringLiteral("id")).toVariant().toString().isEmpty()
                    && !profile.value(QStringLiteral("userId")).toVariant().toString().isEmpty()
                    && profile.value(QStringLiteral("userId")).toVariant().toLongLong() > 0;
                emitOk(callback, id, QJsonObject{
                    {QStringLiteral("authenticated"), authenticated},
                    {QStringLiteral("nickname"), profile.value(QStringLiteral("nickname")).toString()},
                    {QStringLiteral("avatarUrl"), profile.value(QStringLiteral("avatarUrl")).toString()},
                    {QStringLiteral("userId"), profile.value(QStringLiteral("userId")).toVariant().toString()},
                });
            });
        return;
    }

    if (action == QLatin1String("personal")) {
        if (!requestHadSession) {
            emitError(callback, id, QStringLiteral("auth"),
                      QStringLiteral("Sign in to NetEase to open Personal"));
            return;
        }
        handlePersonal(params, sessionCopy, requestAuthEpoch, id, std::move(callback));
        return;
    }

    if (action == QLatin1String("playlistTracks")) {
        handlePlaylistTracks(params, sessionCopy, requestAuthEpoch, id, std::move(callback));
        return;
    }

    if (action == QLatin1String("resolve")) {
        handleResolve(params, sessionCopy, id, std::move(callback));
        return;
    }

    if (action == QLatin1String("artistTracks")) {
        const QString artistId = params.value(QStringLiteral("id")).toVariant().toString();
        sendRequest(QStringLiteral("/api/v1/artist/%1").arg(artistId), {}, CryptoMode::Weapi, sessionCopy,
            [this, id, callback](const HttpResponse &resp) {
                if (resp.status != 200) {
                    emitError(callback, id, failureCategory(resp.status, resp.networkError),
                              extractFailureMessage(resp), resp.status);
                    return;
                }
                const auto artist = resp.body.value(QStringLiteral("artist")).toObject();
                if (artist.isEmpty()) {
                    emitError(callback, id, QStringLiteral("provider"), QStringLiteral("Artist unavailable"));
                    return;
                }
                const auto songs = resp.body.value(QStringLiteral("hotSongs")).toArray();
                QString artwork = artist.value(QStringLiteral("picUrl")).toString();
                if (artwork.isEmpty()) artwork = artist.value(QStringLiteral("img1v1Url")).toString();
                emitOk(callback, id, QJsonObject{
                    {QStringLiteral("code"), 200},
                    {QStringLiteral("songs"), songs},
                    {QStringLiteral("collection"), QJsonObject{
                        {QStringLiteral("providerId"), artist.value(QStringLiteral("id")).toVariant().toString()},
                        {QStringLiteral("kind"), QStringLiteral("artist")},
                        {QStringLiteral("title"), artist.value(QStringLiteral("name")).toString()},
                        {QStringLiteral("artist"), joinStrings(artist.value(QStringLiteral("alias")).toArray())},
                        {QStringLiteral("artwork"), artwork},
                        {QStringLiteral("description"), artist.value(QStringLiteral("briefDesc")).toString()},
                        {QStringLiteral("trackCount"), songs.size()},
                        {QStringLiteral("totalCount"), songs.size()},
                        {QStringLiteral("catalogueTrackCount"), artist.value(QStringLiteral("musicSize")).toInt()},
                        {QStringLiteral("catalogueAlbumCount"), artist.value(QStringLiteral("albumSize")).toInt()},
                        {QStringLiteral("scope"), QStringLiteral("popular")},
                        {QStringLiteral("partial"), false},
                        {QStringLiteral("source"), QStringLiteral("NetEase")},
                    }},
                });
            });
        return;
    }

    handleActionWithResponse(action, params, requestAuthEpoch, dailyDiscovery, requestHadSession, id, std::move(callback));
}

void NeteaseClient::handleActionWithResponse(const QString &action,
                                             const QJsonObject &params,
                                             quint64 requestAuthEpoch,
                                             bool dailyDiscoveryRequest,
                                             bool requestHadSession,
                                             qint64 id,
                                             Callback callback) {
    QString uri;
    QJsonObject data;
    CryptoMode crypto = CryptoMode::Eapi;
    QMap<QString, QString> cookie = m_session;

    if (action == QLatin1String("discoveryPlaylists")) {
        uri = QStringLiteral("/api/personalized/playlist");
        data = {{QStringLiteral("limit"), params.value(QStringLiteral("limit")).toInt(30)},
                {QStringLiteral("total"), true}, {QStringLiteral("n"), 1000}};
        crypto = CryptoMode::Weapi;
        cookie.clear();
    } else if (action == QLatin1String("discoveryNewSongs")) {
        uri = QStringLiteral("/api/v1/discovery/new/songs");
        data = {{QStringLiteral("areaId"), params.value(QStringLiteral("type")).toInt(0)},
                {QStringLiteral("total"), true}};
        crypto = CryptoMode::Weapi;
        cookie.clear();
    } else if (action == QLatin1String("discoveryCharts")) {
        uri = QStringLiteral("/api/toplist");
        crypto = CryptoMode::Weapi;
        cookie.clear();
    } else if (action == QLatin1String("newAlbums")) {
        uri = QStringLiteral("/api/album/new");
        data = {{QStringLiteral("area"), QStringLiteral("ALL")}, {QStringLiteral("offset"), 0},
                {QStringLiteral("total"), true}, {QStringLiteral("limit"), params.value(QStringLiteral("limit")).toInt(30)}};
        crypto = CryptoMode::Weapi;
        cookie.clear();
    } else if (action == QLatin1String("discoveryDailySongs")) {
        uri = QStringLiteral("/api/v3/discovery/recommend/songs");
        crypto = CryptoMode::Weapi;
        cookie.insert(QStringLiteral("os"), QStringLiteral("ios"));
    } else if (action == QLatin1String("discoveryDailyPlaylists")) {
        uri = QStringLiteral("/api/v1/discovery/recommend/resource");
        crypto = CryptoMode::Weapi;
    } else if (action == QLatin1String("search")) {
        uri = QStringLiteral("/api/cloudsearch/pc");
        data = {{QStringLiteral("s"), params.value(QStringLiteral("keywords")).toString()},
                {QStringLiteral("type"), params.value(QStringLiteral("type")).toInt(1)},
                {QStringLiteral("limit"), params.value(QStringLiteral("limit")).toInt(30)},
                {QStringLiteral("offset"), params.value(QStringLiteral("offset")).toInt(0)},
                {QStringLiteral("total"), true}};
        crypto = CryptoMode::Eapi;
    } else if (action == QLatin1String("detail")) {
        uri = QStringLiteral("/api/v3/song/detail");
        data = {{QStringLiteral("c"), detailPayloadForIds(params.value(QStringLiteral("ids")).toVariant().toString())}};
        crypto = CryptoMode::Eapi;
    } else if (action == QLatin1String("lyric")) {
        uri = QStringLiteral("/api/song/lyric/v1");
        data = {{QStringLiteral("id"), params.value(QStringLiteral("id")).toVariant().toString()},
                {QStringLiteral("cp"), false}, {QStringLiteral("tv"), 0}, {QStringLiteral("lv"), 0},
                {QStringLiteral("rv"), 0}, {QStringLiteral("kv"), 0}, {QStringLiteral("yv"), 0},
                {QStringLiteral("ytv"), 0}, {QStringLiteral("yrv"), 0}};
        crypto = CryptoMode::Eapi;
    } else if (action == QLatin1String("album")) {
        uri = QStringLiteral("/api/v1/album/%1").arg(params.value(QStringLiteral("id")).toVariant().toString());
        crypto = CryptoMode::Weapi;
    } else if (action == QLatin1String("artistAlbums")) {
        uri = QStringLiteral("/api/artist/albums/%1").arg(params.value(QStringLiteral("id")).toVariant().toString());
        data = {{QStringLiteral("limit"), params.value(QStringLiteral("limit")).toInt(30)},
                {QStringLiteral("offset"), params.value(QStringLiteral("offset")).toInt(0)},
                {QStringLiteral("total"), true}};
        crypto = CryptoMode::Weapi;
    } else {
        emitError(callback, id, QStringLiteral("provider"), QStringLiteral("Unsupported provider action"));
        return;
    }

    sendRequest(uri, data, crypto, cookie,
        [this, id, requestAuthEpoch, dailyDiscoveryRequest, requestHadSession, callback](const HttpResponse &resp) {
            if (dailyDiscoveryRequest && requestAuthEpoch != m_authEpoch) {
                emitError(callback, id, QStringLiteral("cancelled"), QStringLiteral("Account changed"));
                return;
            }
            if (resp.status != 200) {
                const int code = resp.body.value(QStringLiteral("code")).toInt(resp.status);
                const bool expired = requestHadSession && requestAuthEpoch == m_authEpoch && (code == 301 || code == 401);
                emitError(callback, id, failureCategory(code, resp.networkError),
                          extractFailureMessage(resp), code, expired);
                return;
            }
            const int bodyCode = resp.body.value(QStringLiteral("code")).toInt(200);
            if (bodyCode == 301 || bodyCode == 401 || bodyCode == -460) {
                const bool expired = requestHadSession && requestAuthEpoch == m_authEpoch && (bodyCode == 301 || bodyCode == 401);
                emitError(callback, id, QStringLiteral("auth"),
                          QStringLiteral("NetEase login is required or expired"), bodyCode, expired);
                return;
            }
            if (bodyCode != 0 && bodyCode != 200) {
                QString msg = resp.body.value(QStringLiteral("msg")).toString();
                if (msg.isEmpty()) msg = resp.body.value(QStringLiteral("message")).toString();
                if (msg.isEmpty()) msg = QStringLiteral("NetEase request failed");
                emitError(callback, id, QStringLiteral("provider"), msg, bodyCode);
                return;
            }
            emitOk(callback, id, resp.body);
        });
}

void NeteaseClient::fetchSongDetailsBatched(const QStringList &ids,
                                            const QMap<QString, QString> &cookie,
                                            std::shared_ptr<QHash<QString, QJsonObject>> known,
                                            qsizetype offset,
                                            quint64 requestAuthEpoch,
                                            std::function<void(bool ok, const HttpResponse &err)> done) {
    if (requestAuthEpoch != m_authEpoch) {
        HttpResponse r; r.status = 0; r.errorMessage = QStringLiteral("Account changed");
        done(false, r); return;
    }
    if (offset >= ids.size()) {
        done(true, {}); return;
    }
    const QStringList chunk = ids.mid(offset, 100);
    const QJsonObject data{{QStringLiteral("c"), detailPayloadForIds(chunk.join(','))}};
    sendRequest(QStringLiteral("/api/v3/song/detail"), data, CryptoMode::Eapi, cookie,
        [this, ids, cookie, known, offset, requestAuthEpoch, done = std::move(done)](const HttpResponse &resp) mutable {
            if (requestAuthEpoch != m_authEpoch) {
                HttpResponse r; r.status = 0; r.errorMessage = QStringLiteral("Account changed");
                done(false, r); return;
            }
            if (resp.status != 200) {
                done(false, resp); return;
            }
            const auto songs = resp.body.value(QStringLiteral("songs")).toArray();
            for (const auto &v : songs) {
                const auto song = v.toObject();
                const QString sid = song.value(QStringLiteral("id")).toVariant().toString();
                if (!sid.isEmpty()) known->insert(sid, song);
            }
            fetchSongDetailsBatched(ids, cookie, known, offset + 100, requestAuthEpoch, std::move(done));
        });
}

void NeteaseClient::handlePlaylistTracks(const QJsonObject &params,
                                         const QMap<QString, QString> &cookie,
                                         quint64 requestAuthEpoch,
                                         qint64 id,
                                         Callback callback) {
    const QString playlistId = params.value(QStringLiteral("id")).toVariant().toString();
    const int offset = qMax(0, params.value(QStringLiteral("offset")).toInt(0));

    auto finishWithList = [this, playlistId, offset, cookie, requestAuthEpoch, id, callback](const QJsonObject &list) {
        QStringList rawIds;
        for (const auto &v : list.value(QStringLiteral("trackIds")).toArray()) {
            const QString tid = v.toObject().value(QStringLiteral("id")).toVariant().toString();
            if (!tid.isEmpty() && tid != QLatin1String("0")) rawIds.append(tid);
        }
        const auto embeddedTracks = list.value(QStringLiteral("tracks")).toArray();
        QStringList uniqueIds;
        QSet<QString> seen;
        const auto addUnique = [&](const QString &tid) {
            if (tid.isEmpty() || tid == QLatin1String("0") || seen.contains(tid)) return;
            seen.insert(tid); uniqueIds.append(tid);
        };
        if (!rawIds.isEmpty()) {
            for (const auto &tid : rawIds) addUnique(tid);
        } else {
            for (const auto &v : embeddedTracks)
                addUnique(v.toObject().value(QStringLiteral("id")).toVariant().toString());
        }

        const int declaredCount = list.value(QStringLiteral("trackCount")).toInt(0);
        const int total = rawIds.size() >= declaredCount
            ? static_cast<int>(uniqueIds.size()) : qMax(declaredCount, static_cast<int>(uniqueIds.size()));
        static constexpr int kLimit = 200;
        const QStringList wanted = uniqueIds.mid(offset, kLimit);

        auto known = std::make_shared<QHash<QString, QJsonObject>>();
        for (const auto &v : embeddedTracks) {
            const auto song = v.toObject();
            const QString sid = song.value(QStringLiteral("id")).toVariant().toString();
            if (!sid.isEmpty()) known->insert(sid, song);
        }
        QStringList missing;
        for (const auto &tid : wanted) {
            if (!known->contains(tid)) missing.append(tid);
        }

        fetchSongDetailsBatched(missing, cookie, known, 0, requestAuthEpoch,
            [this, list, wanted, uniqueIds, known, offset, total, id, callback](bool ok, const HttpResponse &err) {
                if (!ok) {
                    emitError(callback, id, failureCategory(err.status, err.networkError),
                              extractFailureMessage(err), err.status);
                    return;
                }
                QJsonArray songs;
                for (const auto &tid : wanted) {
                    if (known->contains(tid)) songs.append(known->value(tid));
                }
                const int loadedEnd = qMin(offset + static_cast<int>(wanted.size()), static_cast<int>(uniqueIds.size()));
                emitOk(callback, id, QJsonObject{
                    {QStringLiteral("code"), 200},
                    {QStringLiteral("songs"), songs},
                    {QStringLiteral("collection"), QJsonObject{
                        {QStringLiteral("providerId"), list.value(QStringLiteral("id")).toVariant().toString()},
                        {QStringLiteral("kind"), QStringLiteral("playlist")},
                        {QStringLiteral("title"), list.value(QStringLiteral("name")).toString()},
                        {QStringLiteral("artist"), list.value(QStringLiteral("creator")).toObject().value(QStringLiteral("nickname")).toString()},
                        {QStringLiteral("artwork"), list.value(QStringLiteral("coverImgUrl")).toString()},
                        {QStringLiteral("description"), list.value(QStringLiteral("description")).toString()},
                        {QStringLiteral("trackCount"), songs.size()},
                        {QStringLiteral("totalCount"), total},
                        {QStringLiteral("partial"), true},
                        {QStringLiteral("requestedCount"), loadedEnd},
                        {QStringLiteral("nextOffset"), loadedEnd},
                        {QStringLiteral("hasMore"), loadedEnd < uniqueIds.size()},
                        {QStringLiteral("listedCount"), uniqueIds.size()},
                        {QStringLiteral("loadLimit"), kLimit},
                        {QStringLiteral("source"), QStringLiteral("NetEase")},
                    }},
                });
            });
    };

    if (offset > 0 && m_playlistSnapshots.contains(playlistId)) {
        finishWithList(m_playlistSnapshots.value(playlistId));
        return;
    }

    sendRequest(QStringLiteral("/api/v6/playlist/detail"),
        QJsonObject{{QStringLiteral("id"), playlistId}, {QStringLiteral("n"), 100000}, {QStringLiteral("s"), 8}},
        CryptoMode::Eapi, cookie,
        [this, playlistId, requestAuthEpoch, id, callback, finishWithList](const HttpResponse &resp) {
            if (resp.status != 200) {
                emitError(callback, id, failureCategory(resp.status, resp.networkError),
                          extractFailureMessage(resp), resp.status);
                return;
            }
            const auto list = resp.body.value(QStringLiteral("playlist")).toObject();
            if (list.isEmpty()) {
                emitError(callback, id, QStringLiteral("provider"), QStringLiteral("Playlist unavailable"));
                return;
            }
            if (requestAuthEpoch == m_authEpoch) {
                if (!m_playlistSnapshots.contains(playlistId)) {
                    while (m_playlistSnapshotOrder.size() >= kMaxPlaylistSnapshots)
                        m_playlistSnapshots.remove(m_playlistSnapshotOrder.takeFirst());
                    m_playlistSnapshotOrder.append(playlistId);
                }
                m_playlistSnapshots.insert(playlistId, list);
            }
            finishWithList(list);
        });
}

void NeteaseClient::handleResolve(const QJsonObject &params,
                                  const QMap<QString, QString> &cookie,
                                  qint64 id,
                                  Callback callback) {
    const QString songId = params.value(QStringLiteral("songId")).toVariant().toString();
    const QString level = params.value(QStringLiteral("level")).toString(QStringLiteral("standard"));

    sendRequest(QStringLiteral("/api/v3/song/detail"),
        QJsonObject{{QStringLiteral("c"), detailPayloadForIds(songId)}},
        CryptoMode::Eapi, cookie,
        [this, songId, level, cookie, id, callback](const HttpResponse &detailResp) {
            const auto detailSongs = detailResp.body.value(QStringLiteral("songs")).toArray();
            const QJsonObject song = (detailResp.status == 200 && !detailSongs.isEmpty())
                ? detailSongs.first().toObject()
                : QJsonObject{};

            QJsonObject urlData{
                {QStringLiteral("ids"), QStringLiteral("[%1]").arg(sanitizedNumericIds(songId))},
                {QStringLiteral("level"), level},
                {QStringLiteral("encodeType"), level == QLatin1String("vivid") ? QStringLiteral("mp3") : QStringLiteral("flac")},
            };
            if (level == QLatin1String("sky"))
                urlData.insert(QStringLiteral("immerseType"), QStringLiteral("c51"));

            QMap<QString, QString> urlCookie = cookie;
            if (level == QLatin1String("vivid")) {
                urlCookie.insert(QStringLiteral("os"), QStringLiteral("android"));
                urlCookie.insert(QStringLiteral("appver"), QStringLiteral("9.5.61"));
            }

            sendRequest(QStringLiteral("/api/song/enhance/player/url/v1"), urlData, CryptoMode::Xeapi, urlCookie,
                [this, song, id, callback](const HttpResponse &urlResp) {
                    if (urlResp.status != 200) {
                        const int code = urlResp.body.value(QStringLiteral("code")).toInt(urlResp.status);
                        emitError(callback, id, failureCategory(code, urlResp.networkError),
                                  extractFailureMessage(urlResp), code);
                        return;
                    }
                    const auto items = urlResp.body.value(QStringLiteral("data")).toArray();
                    const auto item = items.isEmpty() ? QJsonObject{} : items.first().toObject();
                    const QString playUrl = item.value(QStringLiteral("url")).toString();
                    if (playUrl.isEmpty()) {
                        const int code = urlResp.body.value(QStringLiteral("code")).toInt();
                        emitError(callback, id,
                                  (code == 301 || code == 401) ? QStringLiteral("auth") : QStringLiteral("unavailable"),
                                  QStringLiteral("NetEase returned no playable URL (account or rights required)"), code);
                        return;
                    }
                    const auto trialInfo = item.value(QStringLiteral("freeTrialInfo"));
                    emitOk(callback, id, QJsonObject{
                        {QStringLiteral("song"), song},
                        {QStringLiteral("url"), playUrl},
                        {QStringLiteral("trial"), !trialInfo.isNull() && !trialInfo.isUndefined()},
                        {QStringLiteral("trialInfo"), trialInfo.isUndefined() ? QJsonValue::Null : trialInfo},
                        {QStringLiteral("level"), item.value(QStringLiteral("level"))},
                        {QStringLiteral("bitrate"), item.value(QStringLiteral("br"))},
                    });
                });
        });
}

void NeteaseClient::handlePersonal(const QJsonObject &params,
                                   const QMap<QString, QString> &cookie,
                                   quint64 requestAuthEpoch,
                                   qint64 id,
                                   Callback callback) {
    const QString section = params.value(QStringLiteral("section")).toString();
    const QString uid = params.value(QStringLiteral("uid")).toVariant().toString();
    const int offset = qMax(0, params.value(QStringLiteral("offset")).toInt(0));

    auto guardFail = [this, id, requestAuthEpoch, callback](const HttpResponse &resp) {
        if (requestAuthEpoch != m_authEpoch) {
            emitError(callback, id, QStringLiteral("cancelled"), QStringLiteral("Account changed"));
            return;
        }
        const int code = resp.body.value(QStringLiteral("code")).toInt(resp.status);
        emitError(callback, id, failureCategory(code, resp.networkError),
                  extractFailureMessage(resp), code, code == 301 || code == 401);
    };

    if (section == QLatin1String("createdPlaylists") || section == QLatin1String("savedPlaylists")) {
        if (uid.isEmpty()) { emitError(callback, id, QStringLiteral("provider"), QStringLiteral("Account identity unavailable")); return; }
        const bool wantCreated = (section == QLatin1String("createdPlaylists"));
        sendRequest(QStringLiteral("/api/user/playlist"),
            QJsonObject{{QStringLiteral("uid"), uid}, {QStringLiteral("limit"), 50}, {QStringLiteral("offset"), offset}, {QStringLiteral("includeVideo"), true}},
            CryptoMode::Weapi, cookie,
            [this, uid, offset, wantCreated, requestAuthEpoch, id, callback, guardFail](const HttpResponse &resp) {
                if (requestAuthEpoch != m_authEpoch) { emitError(callback, id, QStringLiteral("cancelled"), QStringLiteral("Account changed")); return; }
                if (resp.status != 200 || resp.body.value(QStringLiteral("code")).toInt(200) != 200) { guardFail(resp); return; }
                const auto raw = resp.body.value(QStringLiteral("playlist")).toArray();
                QJsonArray items;
                for (const auto &v : raw) {
                    const auto p = v.toObject();
                    const bool created = p.value(QStringLiteral("creator")).toObject().value(QStringLiteral("userId")).toVariant().toString() == uid;
                    if (created == wantCreated) items.append(personalRow(p, QStringLiteral("playlist")));
                }
                bool emptyBeforeEnd = false;
                QJsonObject page = buildPageMeta(offset, static_cast<int>(raw.size()), resp.body,
                    wantCreated ? QStringLiteral("NetEase created playlists · paged account list")
                                : QStringLiteral("NetEase saved playlists · paged account list"),
                    &emptyBeforeEnd);
                if (emptyBeforeEnd) { emitError(callback, id, QStringLiteral("provider"), QStringLiteral("NetEase returned an empty page before the end")); return; }
                page.insert(QStringLiteral("total"), -1);
                emitOk(callback, id, QJsonObject{{QStringLiteral("code"), 200}, {QStringLiteral("items"), validRows(items)}, {QStringLiteral("page"), page}});
            });
        return;
    }

    if (section == QLatin1String("savedAlbums") || section == QLatin1String("savedArtists")) {
        const bool isAlbum = (section == QLatin1String("savedAlbums"));
        sendRequest(isAlbum ? QStringLiteral("/api/album/sublist") : QStringLiteral("/api/artist/sublist"),
            QJsonObject{{QStringLiteral("offset"), offset}, {QStringLiteral("limit"), 50}, {QStringLiteral("total"), true}},
            CryptoMode::Weapi, cookie,
            [this, offset, isAlbum, requestAuthEpoch, id, callback, guardFail](const HttpResponse &resp) {
                if (requestAuthEpoch != m_authEpoch) { emitError(callback, id, QStringLiteral("cancelled"), QStringLiteral("Account changed")); return; }
                if (resp.status != 200 || resp.body.value(QStringLiteral("code")).toInt(200) != 200) { guardFail(resp); return; }
                const auto raw = resp.body.value(QStringLiteral("data")).toArray();
                QJsonArray items;
                for (const auto &v : raw)
                    items.append(personalRow(v.toObject(), isAlbum ? QStringLiteral("album") : QStringLiteral("artist")));
                bool emptyBeforeEnd = false;
                const QJsonObject page = buildPageMeta(offset, static_cast<int>(raw.size()), resp.body,
                    isAlbum ? QStringLiteral("NetEase saved albums") : QStringLiteral("NetEase followed artists"),
                    &emptyBeforeEnd);
                if (emptyBeforeEnd) { emitError(callback, id, QStringLiteral("provider"), QStringLiteral("NetEase returned an empty page before the end")); return; }
                emitOk(callback, id, QJsonObject{{QStringLiteral("code"), 200}, {QStringLiteral("items"), validRows(items)}, {QStringLiteral("page"), page}});
            });
        return;
    }

    if (section == QLatin1String("likedSongs")) {
        if (uid.isEmpty()) { emitError(callback, id, QStringLiteral("provider"), QStringLiteral("Account identity unavailable")); return; }
        auto loadPage = [this, offset, cookie, requestAuthEpoch, id, callback, guardFail](const QStringList &ids) {
            const QStringList wanted = ids.mid(offset, 100);
            auto known = std::make_shared<QHash<QString, QJsonObject>>();
            fetchSongDetailsBatched(wanted, cookie, known, 0, requestAuthEpoch,
                [this, ids, wanted, known, offset, requestAuthEpoch, id, callback, guardFail](bool ok, const HttpResponse &err) {
                    if (requestAuthEpoch != m_authEpoch) { emitError(callback, id, QStringLiteral("cancelled"), QStringLiteral("Account changed")); return; }
                    if (!ok) { guardFail(err); return; }
                    QJsonArray songs;
                    for (const auto &sid : wanted) {
                        if (known->contains(sid)) {
                            const auto song = known->value(sid);
                            if (!song.value(QStringLiteral("id")).toVariant().toString().isEmpty()
                                && !song.value(QStringLiteral("name")).toString().isEmpty())
                                songs.append(song);
                        }
                    }
                    const int nextOffset = offset + static_cast<int>(wanted.size());
                    emitOk(callback, id, QJsonObject{
                        {QStringLiteral("code"), 200},
                        {QStringLiteral("songs"), songs},
                        {QStringLiteral("page"), QJsonObject{
                            {QStringLiteral("nextOffset"), nextOffset},
                            {QStringLiteral("more"), nextOffset < ids.size()},
                            {QStringLiteral("total"), static_cast<int>(ids.size())},
                            {QStringLiteral("omittedCount"), static_cast<int>(wanted.size() - songs.size())},
                            {QStringLiteral("scopeLabel"), QStringLiteral("NetEase liked songs · account ID order")},
                        }},
                    });
                });
        };
        if (offset > 0) {
            if (!m_likedSnapshots.contains(uid)) {
                emitError(callback, id, QStringLiteral("provider"), QStringLiteral("Liked-song snapshot expired; refresh Personal"));
                return;
            }
            loadPage(m_likedSnapshots.value(uid));
            return;
        }
        sendRequest(QStringLiteral("/api/song/like/get"), QJsonObject{{QStringLiteral("uid"), uid}},
            CryptoMode::Eapi, cookie,
            [this, uid, requestAuthEpoch, id, callback, guardFail, loadPage](const HttpResponse &resp) {
                if (requestAuthEpoch != m_authEpoch) { emitError(callback, id, QStringLiteral("cancelled"), QStringLiteral("Account changed")); return; }
                if (resp.status != 200 || resp.body.value(QStringLiteral("code")).toInt(200) != 200) { guardFail(resp); return; }
                QStringList ids;
                QSet<QString> seen;
                for (const auto &v : resp.body.value(QStringLiteral("ids")).toArray()) {
                    const QString sid = v.toVariant().toString();
                    if (!sid.isEmpty() && sid != QLatin1String("0") && !seen.contains(sid)) {
                        seen.insert(sid); ids.append(sid);
                    }
                }
                m_likedSnapshots.clear();
                m_likedSnapshots.insert(uid, ids);
                loadPage(ids);
            });
        return;
    }

    if (section == QLatin1String("recentSongs")) {
        sendRequest(QStringLiteral("/api/play-record/song/list"), QJsonObject{{QStringLiteral("limit"), 100}},
            CryptoMode::Weapi, cookie,
            [this, cookie, requestAuthEpoch, id, callback, guardFail](const HttpResponse &resp) {
                if (requestAuthEpoch != m_authEpoch) { emitError(callback, id, QStringLiteral("cancelled"), QStringLiteral("Account changed")); return; }
                if (resp.status != 200 || resp.body.value(QStringLiteral("code")).toInt(200) != 200) { guardFail(resp); return; }
                const auto rawList = resp.body.value(QStringLiteral("data")).toObject().value(QStringLiteral("list")).toArray();
                QList<QJsonObject> list;
                for (qsizetype i = 0; i < qMin<qsizetype>(100, rawList.size()); ++i)
                    list.append(rawList[i].toObject());
                auto songOf = [](const QJsonObject &entry) -> QJsonObject {
                    const auto dataObj = entry.value(QStringLiteral("data")).toObject();
                    if (dataObj.contains(QStringLiteral("song"))) return dataObj.value(QStringLiteral("song")).toObject();
                    if (!dataObj.isEmpty()) return dataObj;
                    return entry.value(QStringLiteral("song")).toObject();
                };
                QStringList missing;
                QSet<QString> missingSeen;
                for (const auto &entry : list) {
                    const auto s = songOf(entry);
                    if (!s.value(QStringLiteral("name")).toString().isEmpty()) continue;
                    QString sid = entry.value(QStringLiteral("resourceId")).toVariant().toString();
                    if (sid.isEmpty()) sid = s.value(QStringLiteral("id")).toVariant().toString();
                    if (!sid.isEmpty() && sid != QLatin1String("0") && !missingSeen.contains(sid)) {
                        missingSeen.insert(sid); missing.append(sid);
                    }
                }
                auto known = std::make_shared<QHash<QString, QJsonObject>>();
                fetchSongDetailsBatched(missing, cookie, known, 0, requestAuthEpoch,
                    [this, list, songOf, known, requestAuthEpoch, id, callback, guardFail](bool ok, const HttpResponse &err) {
                        if (requestAuthEpoch != m_authEpoch) { emitError(callback, id, QStringLiteral("cancelled"), QStringLiteral("Account changed")); return; }
                        if (!ok) { guardFail(err); return; }
                        QJsonArray records;
                        for (qsizetype i = 0; i < list.size(); ++i) {
                            const auto &entry = list[i];
                            const auto inlineSong = songOf(entry);
                            QString sid = entry.value(QStringLiteral("resourceId")).toVariant().toString();
                            if (sid.isEmpty()) sid = inlineSong.value(QStringLiteral("id")).toVariant().toString();
                            const auto song = !inlineSong.value(QStringLiteral("name")).toString().isEmpty()
                                ? inlineSong : known->value(sid);
                            if (song.value(QStringLiteral("id")).toVariant().toString().isEmpty()
                                || song.value(QStringLiteral("name")).toString().isEmpty())
                                continue;
                            const qint64 playedAt = entry.value(QStringLiteral("playTime")).toVariant().toLongLong();
                            records.append(QJsonObject{
                                {QStringLiteral("song"), song},
                                {QStringLiteral("playedAt"), static_cast<double>(playedAt)},
                                {QStringLiteral("entryId"), QStringLiteral("%1:%2:%3").arg(sid).arg(playedAt).arg(i)},
                            });
                        }
                        emitOk(callback, id, QJsonObject{
                            {QStringLiteral("code"), 200},
                            {QStringLiteral("records"), records},
                            {QStringLiteral("page"), QJsonObject{
                                {QStringLiteral("nextOffset"), static_cast<int>(list.size())},
                                {QStringLiteral("more"), false},
                                {QStringLiteral("total"), -1},
                                {QStringLiteral("omittedCount"), static_cast<int>(list.size() - records.size())},
                                {QStringLiteral("limit"), 100},
                                {QStringLiteral("scopeLabel"), QStringLiteral("NetEase recent plays · latest up to 100 · service order")},
                            }},
                        });
                    });
            });
        return;
    }

    emitError(callback, id, QStringLiteral("provider"), QStringLiteral("Unsupported personal section"));
}

} // namespace MusicProviders::Netease
