#include "BilibiliDetail.h"
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSet>
#include <QTimer>

namespace MusicProviders {
namespace {
bool validBv(const QString &value)
{
    static const QRegularExpression bv(QStringLiteral("^BV[0-9A-Za-z]{10}$"));
    return bv.match(value).hasMatch();
}
bool validId(const MediaId &id)
{
    return id.scope.provider == "bilibili" && id.scope.instance.isEmpty()
        && validBv(id.item);
}
QUrl safeArtwork(QString urlText)
{
    if (urlText.startsWith(QLatin1String("//")))
        urlText.prepend(QLatin1String("https:"));
    const QUrl url(urlText);
    return (url.scheme() == QLatin1String("https") || url.scheme() == QLatin1String("http"))
        && url.userInfo().isEmpty() ? url : QUrl{};
}
}
BilibiliDetail::BilibiliDetail(QObject *parent, BilibiliSession *session) : QObject(parent), m_transport(this, session) {}

Request *BilibiliDetail::detail(const MediaId &id, QObject *context, Completion<MediaDetail> done)
{
    if (!validId(id)) {
        // Use transport's queued InvalidRequest path to retain cancellation semantics.
        return m_transport.get({}, {}, context, [done](Result<QByteArray> result) {
            done(std::get<Error>(result));
        });
    }
    return m_transport.get(QStringLiteral("/x/web-interface/view"),
        QUrlQuery{{QStringLiteral("bvid"), id.item}}, context,
        [id, done](Result<QByteArray> result) {
            if (const auto *error = std::get_if<Error>(&result)) done(*error);
            else done(decode(id, std::get<QByteArray>(result)));
        });
}
Result<MediaDetail> BilibiliDetail::decode(const MediaId &id, const QByteArray &body)
{
    if (!validId(id)) return Error{ErrorCode::InvalidRequest, QStringLiteral("Invalid Bilibili video identity.")};
    const auto document = QJsonDocument::fromJson(body);
    const auto root = document.object();
    if (!document.isObject() || !root.value("code").isDouble())
        return Error{ErrorCode::InvalidResponse, QStringLiteral("Invalid video response.")};
    const int code = root.value("code").toInt();
    if (code != 0) {
        if (code == -101) return Error{ErrorCode::AuthenticationRequired, QStringLiteral("Please sign in to Bilibili.")};
        if (code == -352) return Error{ErrorCode::VerificationRequired, QStringLiteral("Bilibili verification is required.")};
        return Error{ErrorCode::Unavailable, QStringLiteral("This video is unavailable.")};
    }
    const auto data = root.value("data").toObject();
    MediaDetail detail;
    detail.item = {id, data.value("title").toString(),
        data.value("owner").toObject().value("name").toString(),
        safeArtwork(data.value("pic").toString()), qint64(data.value("duration").toDouble() * 1000)};
    detail.item.id.part.clear();
    if (data.value("bvid").toString() != id.item || detail.item.title.isEmpty())
        return Error{ErrorCode::InvalidResponse, QStringLiteral("Video identity or title is missing.")};
    for (const auto &value : data.value("pages").toArray()) {
        const auto page = value.toObject();
        const qint64 cid = qint64(page.value("cid").toDouble());
        if (cid <= 0) return Error{ErrorCode::InvalidResponse, QStringLiteral("Video part identity is missing.")};
        auto part = detail.item;
        part.id.part = QString::number(cid);
        const QString partTitle = page.value("part").toString().trimmed();
        part.title = partTitle.isEmpty() ? detail.item.title : partTitle;
        part.durationMs = qint64(page.value("duration").toDouble() * 1000);
        detail.parts.append(part);
    }
    if (detail.parts.isEmpty())
        return Error{ErrorCode::InvalidResponse, QStringLiteral("Video contains no playable parts.")};
    detail.item.partCount = int(detail.parts.size());
    for (auto &part : detail.parts)
        part.partCount = 1;
    if (!id.part.isEmpty()) {
        bool found = false;
        for (const auto &part : detail.parts) found |= part.id.part == id.part;
        if (!found) return Error{ErrorCode::Unavailable, QStringLiteral("Requested video part is unavailable.")};
    }
    const auto season = data.value("ugc_season").toObject();
    if (!season.isEmpty()) {
        detail.collectionTitle = season.value("title").toString().trimmed();
        const QString seasonCover = season.value("cover").toString();
        QSet<QString> seen;
        for (const auto &sectionValue : season.value("sections").toArray()) {
            const auto section = sectionValue.toObject();
            for (const auto &epValue : section.value("episodes").toArray()) {
                const auto ep = epValue.toObject();
                const QString bvid = ep.value("bvid").toString();
                if (!validBv(bvid)) continue;
                const auto epPage = ep.value("page").toObject();
                const auto arc = ep.value("arc").toObject();
                qint64 cid = ep.value("cid").toVariant().toLongLong();
                if (cid <= 0) cid = epPage.value("cid").toVariant().toLongLong();
                const QString cidText = cid > 0 ? QString::number(cid) : QString{};
                const QString dedupKey = bvid + QLatin1Char(':') + cidText;
                if (seen.contains(dedupKey)) continue;
                seen.insert(dedupKey);
                QString title = ep.value("title").toString().trimmed();
                if (title.isEmpty()) title = arc.value("title").toString().trimmed();
                if (title.isEmpty()) title = epPage.value("part").toString().trimmed();
                if (title.isEmpty()) title = bvid;
                QString creator = arc.value("author").toObject().value("name").toString().trimmed();
                if (creator.isEmpty()) creator = detail.item.creator;
                QString pic = arc.value("pic").toString();
                if (pic.isEmpty()) pic = seasonCover;
                if (pic.isEmpty()) pic = detail.item.artwork.toString();
                qint64 durationSec = epPage.value("duration").toVariant().toLongLong();
                if (durationSec <= 0) durationSec = arc.value("duration").toVariant().toLongLong();
                MediaItem epItem;
                epItem.id = {id.scope, bvid, cidText};
                epItem.title = title;
                epItem.creator = creator;
                epItem.artwork = safeArtwork(pic);
                epItem.durationMs = durationSec * 1000;
                epItem.partCount = qMax(1, arc.value("videos").toInt(1));
                detail.collection.append(epItem);
            }
        }
    }
    return detail;
}
}
