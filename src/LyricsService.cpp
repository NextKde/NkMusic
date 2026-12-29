#include "LyricsService.h"

#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QRegularExpression>
#include <QSaveFile>
#include <QUrlQuery>

#include <taglib/fileref.h>
#include <taglib/tpropertymap.h>

#include <algorithm>
#include <cmath>
#include <cstdlib>
#include <utility>

namespace {

struct ParsedLine {
    qint64 timeMs = 0;
    QString text;
};

constexpr qint64 kAlignmentToleranceMs = 350;

QList<ParsedLine> parseTimedLines(const QString &text, qint64 *offsetTagMsOut = nullptr)
{
    QList<ParsedLine> parsed;
    qint64 offsetTagMs = 0;
    const QRegularExpression offsetTag(
        QStringLiteral(R"(^\s*\[offset\s*:\s*([+-]?\d+)\s*\]\s*$)"),
        QRegularExpression::CaseInsensitiveOption);
    const QRegularExpression timestamp(
        QStringLiteral(R"(\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\])"));

    const QStringList sourceLines = text.split(QRegularExpression(QStringLiteral("\r?\n")));
    for (const QString &sourceLine : sourceLines) {
        const auto offsetMatch = offsetTag.match(sourceLine);
        if (offsetMatch.hasMatch()) {
            offsetTagMs = offsetMatch.captured(1).toLongLong();
            continue;
        }
        QRegularExpressionMatchIterator matches = timestamp.globalMatch(sourceLine);
        QList<qint64> times;
        qsizetype lyricStart = 0;
        while (matches.hasNext()) {
            const QRegularExpressionMatch match = matches.next();
            const qint64 minutes = match.captured(1).toLongLong();
            const qint64 seconds = match.captured(2).toLongLong();
            const QString fraction = match.captured(3);
            qint64 milliseconds = 0;
            if (!fraction.isEmpty()) {
                if (fraction.size() == 1)
                    milliseconds = fraction.toLongLong() * 100;
                else if (fraction.size() == 2)
                    milliseconds = fraction.toLongLong() * 10;
                else
                    milliseconds = fraction.left(3).toLongLong();
            }
            times.append((minutes * 60 + seconds) * 1000 + milliseconds);
            lyricStart = match.capturedEnd();
        }
        if (times.isEmpty())
            continue;
        const QString lyric = sourceLine.mid(lyricStart).trimmed();
        if (lyric.isEmpty() || lyric == QLatin1String("//"))
            continue;
        for (qint64 time : std::as_const(times))
            parsed.append(ParsedLine{time, lyric});
    }

    if (offsetTagMs != 0) {
        for (ParsedLine &line : parsed)
            line.timeMs = qMax<qint64>(0, line.timeMs - offsetTagMs);
    }
    std::stable_sort(parsed.begin(), parsed.end(), [](const ParsedLine &left, const ParsedLine &right) {
        return left.timeMs < right.timeMs;
    });
    if (offsetTagMsOut)
        *offsetTagMsOut = offsetTagMs;
    return parsed;
}

QList<QString> alignSideTrack(const QList<ParsedLine> &base, const QList<ParsedLine> &secondary)
{
    QList<QString> aligned(base.size());
    if (base.isEmpty() || secondary.isEmpty())
        return aligned;
    QVector<bool> used(secondary.size(), false);
    for (qsizetype i = 0; i < base.size(); ++i) {
        const qint64 t = base.at(i).timeMs;
        qsizetype bestIdx = -1;
        qint64 bestDiff = kAlignmentToleranceMs + 1;
        for (qsizetype j = 0; j < secondary.size(); ++j) {
            if (used.at(j))
                continue;
            const qint64 diff = std::llabs(secondary.at(j).timeMs - t);
            if (diff <= kAlignmentToleranceMs && diff < bestDiff) {
                bestDiff = diff;
                bestIdx = j;
            }
        }
        if (bestIdx >= 0) {
            used[bestIdx] = true;
            const QString candidate = secondary.at(bestIdx).text.trimmed();
            if (!candidate.isEmpty() && candidate != base.at(i).text)
                aligned[i] = candidate;
        }
    }
    return aligned;
}

QString readEmbeddedLyrics(const QString &path)
{
    if (path.isEmpty() || !QFileInfo::exists(path))
        return {};
    const QByteArray encoded = QFile::encodeName(path);
    TagLib::FileRef ref(encoded.constData(), false);
    if (ref.isNull() || !ref.file())
        return {};
    const TagLib::PropertyMap props = ref.file()->properties();
    for (const char *key : {"LYRICS", "UNSYNCEDLYRICS"}) {
        const TagLib::StringList values = props[TagLib::String(key)];
        if (!values.isEmpty()) {
            const QString text = QString::fromUtf8(values.front().to8Bit(true)).trimmed();
            if (!text.isEmpty())
                return text;
        }
    }
    return {};
}

bool isNoiseTag(const QString &inner)
{
    static const QRegularExpression noisePattern(
        QStringLiteral(R"(mv|pv|live|official|audio|video|lyric|lyrics|sub|subs|ver\.?|version|cover|remix|inst\.?|instrumental|karaoke|off\s*vocal|hi-?res|flac|lossless|hq|hd|4k|8k|60fps|1080p|720p|2160p|r&b|神曲|无损|纯享|完整版|翻唱|中日|中字|双语|字幕|歌词|音源|高音质|伴奏|自制|搬运|原画|现场|官方|音译|罗马音|弹唱|钢琴|吉他|合唱|合集|音乐|动态|高清|杜比|HiRes|VOCALOID|UTAU|Synthesizer\s*V)"),
        QRegularExpression::CaseInsensitiveOption);
    return noisePattern.match(inner).hasMatch();
}

} // namespace

LyricsService::LyricsService(QString cachePath, QObject *parent)
    : QObject(parent)
    , m_cachePath(std::move(cachePath))
    , m_network(this)
{
    QDir().mkpath(m_cachePath);
}

QVariantList LyricsService::lines() const { return m_lines; }
int LyricsService::currentLineIndex() const { return m_currentLineIndex; }
qint64 LyricsService::loadedTrackId() const { return m_loadedTrackId; }
bool LyricsService::loading() const { return m_loading; }
QString LyricsService::errorMessage() const { return m_errorMessage; }
bool LyricsService::hasTranslation() const { return m_hasTranslation; }
bool LyricsService::hasRomanization() const { return m_hasRomanization; }
bool LyricsService::synced() const { return m_synced; }
QString LyricsService::sourceLabel() const { return m_sourceLabel; }
int LyricsService::offsetMs() const { return m_offsetMs; }

bool LyricsService::load(const TrackRecord &track)
{
    ++m_generation;
    m_loadedTrackId = track.id;
    if (QNetworkReply *reply = std::exchange(m_reply, nullptr)) {
        reply->abort();
        reply->deleteLater();
    }
    m_lines.clear();
    m_currentLineIndex = -1;
    m_hasTranslation = false;
    m_hasRomanization = false;
    m_synced = true;
    m_sourceLabel.clear();
    emit lyricsChanged();
    emit currentLineChanged();
    setError({});
    setLoading(false);

    if (track.id < 0 || track.source.isEmpty())
        return true;

    if (track.source == QLatin1String("local")) {
        const QFileInfo audio(track.path);
        const QStringList candidates{
            QDir(audio.absolutePath()).filePath(audio.completeBaseName() + QStringLiteral(".lrc")),
            QDir(audio.absolutePath()).filePath(audio.completeBaseName() + QStringLiteral(".LRC")),
        };
        for (const QString &candidate : candidates) {
            QFile file(candidate);
            if (file.open(QIODevice::ReadOnly)) {
                applyLyrics(QString::fromUtf8(file.readAll()), {}, {}, tr("Local .lrc"));
                return true;
            }
        }
        const QString embedded = readEmbeddedLyrics(track.path);
        if (!embedded.isEmpty()) {
            applyLyrics(embedded, {}, {}, tr("Embedded tag"));
            return true;
        }
        if (loadCachedMatch(track))
            return true;
        return false;
    }
    if (track.source == QLatin1String("netease")) {
        setLoading(true);
        return true;
    }
    if (track.source == QLatin1String("wy") && !track.providerId.isEmpty()) {
        loadOnline(track);
        return true;
    }
    if (loadCachedMatch(track))
        return true;
    return false;
}

void LyricsService::beginExternalLoad(qint64 trackId)
{
    if (trackId != m_loadedTrackId)
        m_loadedTrackId = trackId;
    setError({});
    setLoading(true);
}

void LyricsService::setUnavailableError(qint64 trackId, const QString &message)
{
    if (trackId != m_loadedTrackId)
        return;
    setLoading(false);
    setError(message);
}

void LyricsService::setPositionMs(qint64 positionMs)
{
    m_lastPositionMs = positionMs;
    if (!m_synced || m_lines.isEmpty()) {
        if (m_currentLineIndex != -1) {
            m_currentLineIndex = -1;
            emit currentLineChanged();
        }
        return;
    }
    const qint64 effectiveMs = positionMs + m_offsetMs;
    int nextIndex = -1;
    for (qsizetype index = 0; index < m_lines.size(); ++index) {
        const qint64 lineTime = m_lines.at(index).toMap().value(QStringLiteral("timeMs")).toLongLong();
        if (lineTime > effectiveMs)
            break;
        nextIndex = static_cast<int>(index);
    }
    if (nextIndex == m_currentLineIndex)
        return;
    m_currentLineIndex = nextIndex;
    emit currentLineChanged();
}

void LyricsService::setOffsetMs(int offsetMs)
{
    const int clamped = qBound(-10000, offsetMs, 10000);
    if (m_offsetMs == clamped)
        return;
    m_offsetMs = clamped;
    emit offsetChanged();
    setPositionMs(m_lastPositionMs);
}

QVariantList LyricsService::parseLyrics(const QString &lrc, const QString &tlyric,
                                        const QString &romalrc, bool *syncedOut)
{
    const QList<ParsedLine> rawBase = parseTimedLines(lrc);
    if (!rawBase.isEmpty()) {
        QList<ParsedLine> base;
        QList<QString> translations;
        base.reserve(rawBase.size());
        translations.reserve(rawBase.size());

        const bool foldSameTimestamp = tlyric.trimmed().isEmpty();
        for (const ParsedLine &line : rawBase) {
            if (foldSameTimestamp && !base.isEmpty()
                && base.last().timeMs == line.timeMs
                && translations.last().isEmpty()
                && base.last().text != line.text) {
                translations.last() = line.text;
                continue;
            }
            base.append(line);
            translations.append(QString());
        }

        if (!foldSameTimestamp)
            translations = alignSideTrack(base, parseTimedLines(tlyric));
        const QList<QString> romanizations = alignSideTrack(base, parseTimedLines(romalrc));

        QVariantList result;
        result.reserve(base.size());
        for (qsizetype i = 0; i < base.size(); ++i) {
            result.append(QVariantMap{
                {QStringLiteral("timeMs"), base.at(i).timeMs},
                {QStringLiteral("text"), base.at(i).text},
                {QStringLiteral("translation"), translations.at(i)},
                {QStringLiteral("romanization"), romanizations.at(i)},
                {QStringLiteral("synced"), true},
            });
        }
        if (syncedOut)
            *syncedOut = true;
        return result;
    }

    // Plain-text unsynchronized lyric fallback.
    static const QRegularExpression metadataTag(
        QStringLiteral(R"(^\s*\[(?:ti|ar|al|by|offset|length|id|re|ve|total)\s*:.*\]\s*$)"),
        QRegularExpression::CaseInsensitiveOption);
    QVariantList plain;
    const QStringList sourceLines = lrc.split(QRegularExpression(QStringLiteral("\r?\n")));
    for (const QString &sourceLine : sourceLines) {
        if (metadataTag.match(sourceLine).hasMatch())
            continue;
        const QString trimmed = sourceLine.trimmed();
        if (trimmed.isEmpty())
            continue;
        plain.append(QVariantMap{
            {QStringLiteral("timeMs"), qint64(-1)},
            {QStringLiteral("text"), trimmed},
            {QStringLiteral("translation"), QString()},
            {QStringLiteral("romanization"), QString()},
            {QStringLiteral("synced"), false},
        });
    }
    if (syncedOut)
        *syncedOut = false;
    return plain;
}

QVariantList LyricsService::parseLrc(const QString &text)
{
    return parseLyrics(text);
}

QString LyricsService::cleanSearchQuery(const QString &title, const QString &artist,
                                        bool artistIsUploader)
{
    QString raw = title.trimmed();
    if (raw.isEmpty())
        return {};

    // Prefer an inner song title wrapped in 《...》, and only use 「...」/『...』
    // when the bracketed content doesn't look like a generic tag/category label.
    static const QRegularExpression bookMarks(QStringLiteral(R"(《([^》]{1,80})》)"));
    const auto bookMatch = bookMarks.match(raw);
    if (bookMatch.hasMatch()) {
        raw = bookMatch.captured(1).trimmed();
    } else {
        static const QRegularExpression cornerMarks(QStringLiteral(R"([「『]([^」』]{1,80})[」』])"));
        auto it = cornerMarks.globalMatch(raw);
        while (it.hasNext()) {
            const auto m = it.next();
            const QString inner = m.captured(1).trimmed();
            if (isNoiseTag(inner)) {
                raw.remove(m.capturedStart(), m.capturedLength());
                break;
            }
        }
        // Strip leading/trailing 【...】 upload tags.
        static const QRegularExpression squareCjk(QStringLiteral(R"(【([^】]*)】)"));
        QString stripped = raw;
        stripped.replace(squareCjk, QStringLiteral(" "));
        // Strip ASCII/fullwidth bracketed noise tags.
        static const QRegularExpression parenNoise(
            QStringLiteral(R"([\[（(]([^\]）)]*)[\]）)])"));
        QString out;
        qsizetype pos = 0;
        auto pit = parenNoise.globalMatch(stripped);
        while (pit.hasNext()) {
            const auto m = pit.next();
            out += stripped.mid(pos, m.capturedStart() - pos);
            const QString inner = m.captured(1).trimmed();
            if (!isNoiseTag(inner))
                out += m.captured(0);
            else
                out += QLatin1Char(' ');
            pos = m.capturedEnd();
        }
        out += stripped.mid(pos);
        raw = out;
    }

    // Remove trailing quality/version tags outside brackets (e.g., "4K无损完整版").
    static const QRegularExpression trailingNoise(
        QStringLiteral(R"((?:\s*[-|｜/]\s*)?(?:4k|8k|1080p|60fps|hi-?res|flac|无损|完整版|纯享版?|官方版?|动态歌词|高音质|中日字幕|中文字幕|歌词版?)+$)"),
        QRegularExpression::CaseInsensitiveOption);
    raw.remove(trailingNoise);
    raw.replace(QRegularExpression(QStringLiteral(R"(\s+)")), QStringLiteral(" "));
    raw = raw.trimmed();
    if (raw.startsWith(QLatin1Char('-')) || raw.startsWith(QLatin1Char('|')))
        raw = raw.mid(1).trimmed();
    if (raw.endsWith(QLatin1Char('-')) || raw.endsWith(QLatin1Char('|')))
        raw.chop(1);
    raw = raw.trimmed();

    if (!artistIsUploader && !artist.trimmed().isEmpty()) {
        const QString cleanArtist = artist.trimmed();
        if (!raw.contains(cleanArtist, Qt::CaseInsensitive))
            raw = raw.isEmpty() ? cleanArtist : raw + QLatin1Char(' ') + cleanArtist;
    }
    return raw;
}

void LyricsService::loadOnline(const TrackRecord &track)
{
    QString cachedLrc, cachedTlyric, cachedRomalrc, cachedSource;
    if (readJsonCache(cacheFile(track), &cachedLrc, &cachedTlyric, &cachedRomalrc, &cachedSource)) {
        if (!parseLyrics(cachedLrc, cachedTlyric, cachedRomalrc).isEmpty()) {
            applyLyrics(cachedLrc, cachedTlyric, cachedRomalrc,
                        cachedSource.isEmpty() ? tr("NetEase") : cachedSource);
            return;
        }
    }
    QFile legacy(legacyCacheFile(track));
    if (legacy.open(QIODevice::ReadOnly)) {
        const QString text = QString::fromUtf8(legacy.readAll());
        if (!parseLyrics(text).isEmpty()) {
            applyLyrics(text, {}, {}, tr("NetEase"));
            return;
        }
    }

    setLoading(true);
    QUrl url(QStringLiteral("https://music.163.com/api/song/lyric"));
    QUrlQuery query;
    query.addQueryItem(QStringLiteral("id"), track.providerId);
    query.addQueryItem(QStringLiteral("lv"), QStringLiteral("-1"));
    query.addQueryItem(QStringLiteral("kv"), QStringLiteral("-1"));
    query.addQueryItem(QStringLiteral("tv"), QStringLiteral("-1"));
    query.addQueryItem(QStringLiteral("rv"), QStringLiteral("-1"));
    url.setQuery(query);
    QNetworkRequest request(url);
    request.setTransferTimeout(12000);
    request.setRawHeader("Referer", "https://music.163.com/");
    request.setRawHeader("User-Agent", "Mozilla/5.0 KOS-Music/1.0");
    const quint64 generation = m_generation;
    const QString target = cacheFile(track);
    QNetworkReply *reply = m_network.get(request);
    m_reply = reply;
    connect(reply, &QNetworkReply::finished, this, [this, generation, target, reply] {
        if (m_reply == reply)
            m_reply = nullptr;
        if (generation != m_generation) {
            reply->deleteLater();
            return;
        }
        setLoading(false);
        if (reply->error() != QNetworkReply::NoError) {
            applyLyrics({}, {}, {}, {}, tr("Unable to load lyrics: %1").arg(reply->errorString()));
            reply->deleteLater();
            return;
        }
        const QJsonObject root = QJsonDocument::fromJson(reply->readAll()).object();
        const QString original = root.value(QStringLiteral("lrc")).toObject()
                                     .value(QStringLiteral("lyric")).toString();
        const QString translated = root.value(QStringLiteral("tlyric")).toObject()
                                       .value(QStringLiteral("lyric")).toString();
        const QString romanized = root.value(QStringLiteral("romalrc")).toObject()
                                      .value(QStringLiteral("lyric")).toString();
        const QString primary = original.isEmpty() ? translated : original;
        const QString secondary = original.isEmpty() ? QString() : translated;
        if (parseLyrics(primary, secondary, romanized).isEmpty()) {
            applyLyrics({}, {}, {}, {}, tr("No synchronized lyrics were returned"));
        } else {
            writeJsonCache(target, primary, secondary, romanized, tr("NetEase"));
            applyLyrics(primary, secondary, romanized, tr("NetEase"));
        }
        reply->deleteLater();
    });
}

bool LyricsService::loadCachedMatch(const TrackRecord &track)
{
    QString lrc, tlyric, romalrc, sourceLabel;
    if (!readJsonCache(matchCacheFile(track), &lrc, &tlyric, &romalrc, &sourceLabel))
        return false;
    if (parseLyrics(lrc, tlyric, romalrc).isEmpty())
        return false;
    applyLyrics(lrc, tlyric, romalrc, sourceLabel.isEmpty() ? tr("Matched lyrics") : sourceLabel);
    return true;
}

void LyricsService::saveCachedMatch(const TrackRecord &track, const QString &lrc,
                                    const QString &tlyric, const QString &romalrc,
                                    const QString &sourceLabel)
{
    if (track.id < 0 || parseLyrics(lrc, tlyric, romalrc).isEmpty())
        return;
    writeJsonCache(matchCacheFile(track), lrc, tlyric, romalrc, sourceLabel);
}

void LyricsService::writeJsonCache(const QString &path, const QString &lrc,
                                   const QString &tlyric, const QString &romalrc,
                                   const QString &sourceLabel) const
{
    QJsonObject obj;
    obj.insert(QStringLiteral("lrc"), lrc);
    if (!tlyric.isEmpty())
        obj.insert(QStringLiteral("tlyric"), tlyric);
    if (!romalrc.isEmpty())
        obj.insert(QStringLiteral("romalrc"), romalrc);
    if (!sourceLabel.isEmpty())
        obj.insert(QStringLiteral("source"), sourceLabel);
    QSaveFile file(path);
    if (file.open(QIODevice::WriteOnly)) {
        file.write(QJsonDocument(obj).toJson(QJsonDocument::Compact));
        file.commit();
    }
}

bool LyricsService::readJsonCache(const QString &path, QString *lrc, QString *tlyric,
                                  QString *romalrc, QString *sourceLabel) const
{
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly))
        return false;
    const auto doc = QJsonDocument::fromJson(file.readAll());
    if (!doc.isObject())
        return false;
    const QJsonObject obj = doc.object();
    if (lrc) *lrc = obj.value(QStringLiteral("lrc")).toString();
    if (tlyric) *tlyric = obj.value(QStringLiteral("tlyric")).toString();
    if (romalrc) *romalrc = obj.value(QStringLiteral("romalrc")).toString();
    if (sourceLabel) *sourceLabel = obj.value(QStringLiteral("source")).toString();
    return true;
}

void LyricsService::applyLyrics(const QString &lrc, const QString &tlyric,
                                const QString &romalrc, const QString &sourceLabel,
                                const QString &error)
{
    bool isSynced = true;
    m_lines = parseLyrics(lrc, tlyric, romalrc, &isSynced);
    m_synced = m_lines.isEmpty() ? true : isSynced;
    m_hasTranslation = false;
    m_hasRomanization = false;
    for (const QVariant &entry : std::as_const(m_lines)) {
        const QVariantMap map = entry.toMap();
        if (!map.value(QStringLiteral("translation")).toString().isEmpty())
            m_hasTranslation = true;
        if (!map.value(QStringLiteral("romanization")).toString().isEmpty())
            m_hasRomanization = true;
        if (m_hasTranslation && m_hasRomanization)
            break;
    }
    m_sourceLabel = m_lines.isEmpty() ? QString() : sourceLabel;
    m_currentLineIndex = -1;
    setError(error);
    emit lyricsChanged();
    emit currentLineChanged();
}

void LyricsService::setLoading(bool loading)
{
    if (m_loading == loading)
        return;
    m_loading = loading;
    emit loadingChanged();
}

void LyricsService::setError(const QString &message)
{
    if (m_errorMessage == message)
        return;
    m_errorMessage = message;
    emit errorMessageChanged();
}

QString LyricsService::cacheFile(const TrackRecord &track) const
{
    return QDir(m_cachePath).filePath(
        QStringLiteral("%1-%2.v2.json").arg(track.source, track.providerId));
}

QString LyricsService::legacyCacheFile(const TrackRecord &track) const
{
    return QDir(m_cachePath).filePath(
        QStringLiteral("%1-%2.lrc").arg(track.source, track.providerId));
}

QString LyricsService::matchCacheFile(const TrackRecord &track) const
{
    const QString key = track.source + QLatin1Char('|')
        + (track.providerId.isEmpty() ? track.path : track.providerId);
    const QByteArray digest = QCryptographicHash::hash(key.toUtf8(), QCryptographicHash::Sha1).toHex();
    return QDir(m_cachePath).filePath(QStringLiteral("match-%1.v2.json").arg(QString::fromLatin1(digest)));
}

void LyricsService::setProviderLyrics(qint64 trackId, const QString &lrc,
                                      const QString &tlyric, const QString &romalrc,
                                      const QString &sourceLabel, const QString &error)
{
    if (trackId != m_loadedTrackId)
        return;
    setLoading(false);
    applyLyrics(lrc, tlyric, romalrc, sourceLabel, error);
}

void LyricsService::setProviderLyrics(qint64 trackId, const QString &text, const QString &error)
{
    setProviderLyrics(trackId, text, {}, {}, {}, error);
}
