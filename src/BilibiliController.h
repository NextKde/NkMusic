#pragma once
#include "MusicTypes.h"
#include "BilibiliLibraryController.h"
#include "BilibiliDiscoveryController.h"
#include "providers/bilibili/BilibiliSearch.h"
#include "providers/bilibili/BilibiliPlaybackResolver.h"
#include <QVariantList>
#include <QtQmlIntegration/qqmlintegration.h>
#include <optional>
class BilibiliController : public QObject {
    Q_OBJECT
    QML_ANONYMOUS
    Q_PROPERTY(BilibiliAccountController *account READ account CONSTANT)
    Q_PROPERTY(BilibiliLibraryController *library READ library CONSTANT)
    Q_PROPERTY(BilibiliDiscoveryController *discovery READ discovery CONSTANT)
    Q_PROPERTY(QVariantList results READ results NOTIFY changed)
    Q_PROPERTY(QVariantList parts READ parts NOTIFY changed)
    Q_PROPERTY(QVariantList collection READ collection NOTIFY changed)
    Q_PROPERTY(QString detailTitle READ detailTitle NOTIFY changed)
    Q_PROPERTY(QString detailCreator READ detailCreator NOTIFY changed)
    Q_PROPERTY(QString detailArtwork READ detailArtwork NOTIFY changed)
    Q_PROPERTY(QString detailBvid READ detailBvid NOTIFY changed)
    Q_PROPERTY(QString collectionTitle READ collectionTitle NOTIFY changed)
    Q_PROPERTY(bool detailLoading READ detailLoading NOTIFY changed)
    Q_PROPERTY(QString detailError READ detailError NOTIFY changed)
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    Q_PROPERTY(QString error READ error NOTIFY changed)
    Q_PROPERTY(bool hasMore READ hasMore NOTIFY changed)
public:
    explicit BilibiliController(QObject *parent = nullptr);
    BilibiliAccountController *account() { return &m_account; }
    BilibiliLibraryController *library() { return &m_library; }
    BilibiliDiscoveryController *discovery() { return &m_discovery; }
    QVariantList results() const;
    QVariantList parts() const;
    QVariantList collection() const;
    QString detailTitle() const { return m_detailTitle; }
    QString detailCreator() const { return m_detailCreator; }
    QString detailArtwork() const { return m_detailArtwork; }
    QString detailBvid() const { return m_detailBvid; }
    QString collectionTitle() const { return m_collectionTitle; }
    bool detailLoading() const { return m_detailLoading; }
    QString detailError() const { return m_detailError; }
    std::optional<TrackRecord> trackForSource(const QString &source, int row) const;
    QList<TrackRecord> detailTracks(bool collection) const;
    QString detailPlaylistName(bool collection) const;
    bool busy() const { return m_busy; }
    QString error() const { return m_error; }
    bool hasMore() const { return !m_next.isEmpty(); }
    Q_INVOKABLE void search(const QString &query);
    Q_INVOKABLE void loadMore();
    Q_INVOKABLE void openParts(int row);
    Q_INVOKABLE void openPartsForBvid(const QString &bvid, const QString &title = {}, const QString &creator = {}, const QString &artwork = {});
    Q_INVOKABLE void openPartsForSource(const QString &source, int row);
    Q_INVOKABLE void retryParts();
    Q_INVOKABLE void play(int row);
    Q_INVOKABLE void playPart(int row);
    Q_INVOKABLE void playAllParts();
    Q_INVOKABLE void enqueue(int row);
    Q_INVOKABLE void enqueuePart(int row);
    Q_INVOKABLE void enqueueAllParts();
    Q_INVOKABLE void playCollectionItem(int row);
    Q_INVOKABLE void playAllCollection();
    Q_INVOKABLE void enqueueCollectionItem(int row);
    Q_INVOKABLE void enqueueAllCollection();
    Q_INVOKABLE void playSourceNext(const QString &source, int row);
    Q_INVOKABLE void cancelBrowse();
    void prepare(qint64 trackId, const QString &providerId);
    void cancelPlayback();
signals:
    void changed();
    void trackSelected(const TrackRecord &track);
    void tracksSelected(const QList<TrackRecord> &tracks, int startIndex);
    void trackEnqueued(const TrackRecord &track);
    void tracksEnqueued(const QList<TrackRecord> &tracks);
    void trackPlayNext(const TrackRecord &track);
    void directDetailLoaded(int partCount, int collectionCount, int requestedPartIndex);
    void resolved(qint64 trackId, const MusicProviders::PlaybackSource &source);
    void failed(qint64 trackId, const QString &message);
private:
    void fetch(bool more);
    void select(const MusicProviders::MediaItem &);
    void applyDetail(const MusicProviders::MediaDetail &detail);
    MusicProviders::BilibiliSession m_session;
    BilibiliAccountController m_account;
    BilibiliLibraryController m_library;
    BilibiliDiscoveryController m_discovery;
    MusicProviders::BilibiliSearch m_search;
    MusicProviders::BilibiliDetail m_detail;
    MusicProviders::BilibiliPlaybackResolver m_resolver;
    QPointer<MusicProviders::Request> m_searchRequest, m_detailRequest, m_playRequest;
    QList<MusicProviders::MediaItem> m_results, m_parts, m_collection;
    QString m_detailTitle, m_detailCreator, m_detailArtwork, m_detailBvid, m_collectionTitle, m_detailError;
    bool m_detailLoading = false;
    QString m_query, m_next, m_error;
    bool m_busy = false;
};
