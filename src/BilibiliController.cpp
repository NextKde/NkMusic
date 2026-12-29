#include "BilibiliController.h"
#include <QRegularExpression>
#include <QUrlQuery>
using namespace MusicProviders;
namespace {
QVariantList rows(const QList<MediaItem> &items) {
    QVariantList result;
    for (const auto &item : items) result.append(QVariantMap{
        {"title", item.title}, {"creator", item.creator}, {"artwork", item.artwork},
        {"bvid", item.id.item}, {"cid", item.id.part}, {"durationMs", item.durationMs},
        {"partCount", item.partCount}});
    return result;
}
TrackRecord toTrackRecord(const MediaItem &item, const QString &album = {}) {
    TrackRecord track;
    track.source = "bilibili";
    track.providerId = item.id.item + (item.id.part.isEmpty() ? QString{} : ":" + item.id.part);
    track.path = "bilibili:" + track.providerId;
    track.title = item.title; track.artist = item.creator; track.album = album;
    track.artworkUrl = item.artwork.toString();
    track.durationMs = item.durationMs; track.format = "AAC";
    return track;
}
QList<TrackRecord> toTrackRecords(const QList<MediaItem> &items, const QString &album = {}) {
    QList<TrackRecord> tracks;
    tracks.reserve(items.size());
    for (const auto &item : items) tracks.append(toTrackRecord(item, album));
    return tracks;
}
}
BilibiliController::BilibiliController(QObject *parent) : QObject(parent), m_session(this), m_account(m_session, this),
    m_library(m_session, m_account, this), m_discovery(m_session, m_account, this), m_search(this, &m_session), m_detail(this, &m_session), m_resolver(this, &m_session) {
    connect(&m_library, &BilibiliLibraryController::selected, this, &BilibiliController::select);
    connect(&m_library, &BilibiliLibraryController::tracksSelected, this, [this](const QList<MediaItem> &items, int startIndex) {
        emit tracksSelected(toTrackRecords(items), startIndex);
    });
    connect(&m_library, &BilibiliLibraryController::enqueued, this, [this](const MediaItem &item) {
        emit trackEnqueued(toTrackRecord(item));
    });
    connect(&m_library, &BilibiliLibraryController::allEnqueued, this, [this](const QList<MediaItem> &items) {
        emit tracksEnqueued(toTrackRecords(items));
    });
    connect(&m_discovery, &BilibiliDiscoveryController::selected, this, &BilibiliController::select);
    connect(&m_discovery, &BilibiliDiscoveryController::tracksSelected, this, [this](const QList<MediaItem> &items, int startIndex) {
        emit tracksSelected(toTrackRecords(items), startIndex);
    });
    connect(&m_discovery, &BilibiliDiscoveryController::enqueued, this, [this](const MediaItem &item) {
        emit trackEnqueued(toTrackRecord(item));
    });
    connect(&m_discovery, &BilibiliDiscoveryController::sectionEnqueued, this, [this](const QList<MediaItem> &items) {
        emit tracksEnqueued(toTrackRecords(items));
    });
    connect(&m_account, &BilibiliAccountController::sessionChanged, this, [this] { cancelBrowse(); cancelPlayback(); });
}
QVariantList BilibiliController::results() const { return rows(m_results); }
QVariantList BilibiliController::parts() const { return rows(m_parts); }
QVariantList BilibiliController::collection() const { return rows(m_collection); }
void BilibiliController::cancelBrowse() {
    delete m_searchRequest; delete m_detailRequest;
    m_searchRequest = nullptr; m_detailRequest = nullptr;
    m_busy = false; m_results.clear(); m_parts.clear(); m_collection.clear();
    m_detailTitle.clear(); m_detailCreator.clear(); m_detailArtwork.clear();
    m_detailBvid.clear(); m_collectionTitle.clear(); m_detailError.clear(); m_detailLoading = false;
    m_next.clear(); m_error.clear(); emit changed();
}
void BilibiliController::applyDetail(const MediaDetail &detail) {
    m_detailBvid = detail.item.id.item;
    m_detailTitle = detail.item.title;
    m_detailCreator = detail.item.creator;
    m_detailArtwork = detail.item.artwork.toString();
    m_parts = detail.parts;
    m_collectionTitle = detail.collectionTitle;
    m_collection = detail.collection;
}
void BilibiliController::search(const QString &query) {
    cancelBrowse(); m_query = query.trimmed();
    if (m_query.isEmpty()) return;
    // Accept a BV identifier anywhere in an official video URL or pasted text, with optional ?p=N.
    static const QRegularExpression bvPattern(QStringLiteral("(BV[0-9A-Za-z]{10})"));
    const auto match = bvPattern.match(m_query);
    if (match.hasMatch()) {
        const QString bv = match.captured(1);
        int requestedPartIndex = -1;
        const QUrl url(m_query);
        if (url.hasQuery()) {
            bool ok = false;
            const int p = QUrlQuery(url).queryItemValue(QStringLiteral("p")).toInt(&ok);
            if (ok && p > 0) requestedPartIndex = p - 1;
        }
        m_busy = true; m_detailLoading = true; m_detailBvid = bv; emit changed();
        m_detailRequest = m_detail.detail({{"bilibili", {}, {}}, bv, {}}, this, [this, requestedPartIndex](Result<MediaDetail> result) {
            m_busy = false; m_detailLoading = false;
            if (auto error = std::get_if<Error>(&result)) {
                m_error = error->message;
                m_detailError = error->message;
            } else {
                const auto detail = std::get<MediaDetail>(result);
                m_results = {detail.item};
                applyDetail(detail);
                emit changed();
                emit directDetailLoaded(int(m_parts.size()), int(m_collection.size()), requestedPartIndex);
                return;
            }
            emit changed();
        });
        return;
    }
    fetch(false);
}
void BilibiliController::fetch(bool more) {
    delete m_searchRequest;
    m_busy = true; m_error.clear(); emit changed();
    m_searchRequest = m_search.search({"bilibili", {}, {}}, m_query, {more ? m_next : QString{}, 20}, this,
        [this, more](Result<Page<MediaItem>> result) {
            m_busy = false;
            if (auto error = std::get_if<Error>(&result)) m_error = error->message;
            else {
                auto page = std::get<Page<MediaItem>>(result);
                if (!more) m_results.clear();
                for (const auto &item : page.items) {
                    bool duplicate = false;
                    for (const auto &old : m_results) duplicate |= old.id == item.id;
                    if (!duplicate) m_results.append(item);
                }
                m_next = page.nextCursor;
            }
            emit changed();
        });
}
void BilibiliController::loadMore() { if (!m_busy && !m_next.isEmpty()) fetch(true); }
void BilibiliController::openParts(int row) {
    openPartsForSource(QStringLiteral("bilibiliSearch"), row);
}
void BilibiliController::openPartsForBvid(const QString &rawBvid, const QString &title, const QString &creator, const QString &artwork) {
    const QString bvid = rawBvid.section(':', 0, 0).trimmed();
    static const QRegularExpression pattern(QStringLiteral("^BV[0-9A-Za-z]{10}$"));
    if (!pattern.match(bvid).hasMatch()) return;
    delete m_detailRequest; m_detailRequest = nullptr;
    m_parts.clear(); m_collection.clear(); m_collectionTitle.clear();
    m_detailBvid = bvid; m_detailTitle = title; m_detailCreator = creator; m_detailArtwork = artwork;
    m_detailError.clear(); m_detailLoading = true; emit changed();
    m_detailRequest = m_detail.detail({{"bilibili", {}, {}}, bvid, {}}, this, [this](Result<MediaDetail> result) {
        m_detailLoading = false;
        if (auto error = std::get_if<Error>(&result)) m_detailError = error->message;
        else applyDetail(std::get<MediaDetail>(result));
        emit changed();
    });
}
void BilibiliController::openPartsForSource(const QString &source, int row) {
    std::optional<MediaItem> item;
    if (source == QLatin1String("bilibiliSearch") && row >= 0 && row < m_results.size()) {
        item = m_results.at(row);
    } else if (source == QLatin1String("bilibiliLibrary")) {
        item = m_library.itemAt(row);
    } else if (source.startsWith(QLatin1String("bilibiliDiscovery:"))) {
        item = m_discovery.itemAt(source.mid(18), row);
    } else if (source == QLatin1String("bilibiliCollection") && row >= 0 && row < m_collection.size()) {
        item = m_collection.at(row);
    } else if (source == QLatin1String("bilibiliPart") && row >= 0 && row < m_parts.size()) {
        item = m_parts.at(row);
    }
    if (!item) return;
    openPartsForBvid(item->id.item, item->title, item->creator, item->artwork.toString());
}
void BilibiliController::retryParts() {
    if (!m_detailBvid.isEmpty())
        openPartsForBvid(m_detailBvid, m_detailTitle, m_detailCreator, m_detailArtwork);
}
std::optional<TrackRecord> BilibiliController::trackForSource(const QString &source, int row) const {
    if (source == QLatin1String("bilibiliSearch")) {
        if (row >= 0 && row < m_results.size()) return toTrackRecord(m_results.at(row));
        return std::nullopt;
    }
    if (source == QLatin1String("bilibiliPart")) {
        if (row >= 0 && row < m_parts.size()) return toTrackRecord(m_parts.at(row), m_detailTitle);
        return std::nullopt;
    }
    if (source == QLatin1String("bilibiliCollection")) {
        if (row >= 0 && row < m_collection.size()) {
            const QString album = m_collectionTitle.isEmpty() ? m_detailTitle : m_collectionTitle;
            return toTrackRecord(m_collection.at(row), album);
        }
        return std::nullopt;
    }
    if (source == QLatin1String("bilibiliLibrary")) {
        const auto item = m_library.itemAt(row);
        return item ? std::optional<TrackRecord>(toTrackRecord(*item)) : std::nullopt;
    }
    if (source.startsWith(QLatin1String("bilibiliDiscovery:"))) {
        const auto item = m_discovery.itemAt(source.mid(18), row);
        return item ? std::optional<TrackRecord>(toTrackRecord(*item)) : std::nullopt;
    }
    return std::nullopt;
}
QList<TrackRecord> BilibiliController::detailTracks(bool collection) const {
    if (collection) {
        const QString album = m_collectionTitle.isEmpty() ? m_detailTitle : m_collectionTitle;
        return toTrackRecords(m_collection, album);
    }
    return toTrackRecords(m_parts, m_detailTitle);
}
QString BilibiliController::detailPlaylistName(bool collection) const {
    if (collection && !m_collectionTitle.isEmpty()) return m_collectionTitle;
    if (!m_detailTitle.isEmpty()) return m_detailTitle;
    return m_detailBvid;
}
void BilibiliController::select(const MediaItem &item) {
    emit trackSelected(toTrackRecord(item));
}
void BilibiliController::play(int row) {
    if (row < 0 || row >= m_results.size()) return;
    emit tracksSelected(toTrackRecords(m_results), row);
}
void BilibiliController::playPart(int row) {
    if (row < 0 || row >= m_parts.size()) return;
    emit tracksSelected(toTrackRecords(m_parts, m_detailTitle), row);
}
void BilibiliController::playAllParts() {
    playPart(0);
}
void BilibiliController::enqueue(int row) {
    if (row >= 0 && row < m_results.size()) emit trackEnqueued(toTrackRecord(m_results[row]));
}
void BilibiliController::enqueuePart(int row) {
    if (row >= 0 && row < m_parts.size()) emit trackEnqueued(toTrackRecord(m_parts[row], m_detailTitle));
}
void BilibiliController::enqueueAllParts() {
    if (!m_parts.isEmpty()) emit tracksEnqueued(toTrackRecords(m_parts, m_detailTitle));
}
void BilibiliController::playCollectionItem(int row) {
    if (row < 0 || row >= m_collection.size()) return;
    const QString album = m_collectionTitle.isEmpty() ? m_detailTitle : m_collectionTitle;
    emit tracksSelected(toTrackRecords(m_collection, album), row);
}
void BilibiliController::playAllCollection() {
    playCollectionItem(0);
}
void BilibiliController::enqueueCollectionItem(int row) {
    if (row >= 0 && row < m_collection.size()) {
        const QString album = m_collectionTitle.isEmpty() ? m_detailTitle : m_collectionTitle;
        emit trackEnqueued(toTrackRecord(m_collection[row], album));
    }
}
void BilibiliController::enqueueAllCollection() {
    if (!m_collection.isEmpty()) {
        const QString album = m_collectionTitle.isEmpty() ? m_detailTitle : m_collectionTitle;
        emit tracksEnqueued(toTrackRecords(m_collection, album));
    }
}
void BilibiliController::playSourceNext(const QString &source, int row) {
    const auto track = trackForSource(source, row);
    if (track) emit trackPlayNext(*track);
}
void BilibiliController::cancelPlayback() { delete m_playRequest; }
void BilibiliController::prepare(qint64 trackId, const QString &providerId) {
    cancelPlayback();
    MediaId id{{"bilibili", {}, {}}, providerId.section(':', 0, 0), providerId.section(':', 1, 1)};
    m_playRequest = m_resolver.resolve(id, "AAC", this, [this, trackId](Result<PlaybackSource> result) {
        if (auto error = std::get_if<Error>(&result)) emit failed(trackId, error->message);
        else emit resolved(trackId, std::get<PlaybackSource>(result));
    });
}
