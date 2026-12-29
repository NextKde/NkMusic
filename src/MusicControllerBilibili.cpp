#include "MusicController.h"
void MusicController::setupBilibili() {
    connect(m_bilibili.account(), &BilibiliAccountController::sessionChanged, this, [this] {
        const auto track = findTrack(currentTrackId());
        if (track && track->source == "bilibili") { stop(); m_loadedTrackId = -1; m_streamAvailabilityConfirmed = false; }
    });
    connect(&m_bilibili, &BilibiliController::trackSelected, this, [this](const TrackRecord &track) {
        QString error;
        const auto id = m_database.addExternalTrack(track, &error);
        if (id < 0) { setError(error); return; }
        refreshLibrary();
        setQueue({id}, 0);
        startCurrentTrack();
    });
    connect(&m_bilibili, &BilibiliController::tracksSelected, this, [this](const QList<TrackRecord> &tracks, int startIndex) {
        if (tracks.isEmpty()) return;
        QList<qint64> ids;
        ids.reserve(tracks.size());
        for (const auto &track : tracks) {
            QString error;
            const auto id = m_database.addExternalTrack(track, &error);
            if (id < 0) { setError(error); return; }
            ids.append(id);
        }
        refreshLibrary();
        const int idx = std::clamp(startIndex, 0, static_cast<int>(ids.size()) - 1);
        setQueue(ids, idx);
        startCurrentTrack();
    });
    connect(&m_bilibili, &BilibiliController::trackEnqueued, this, [this](const TrackRecord &track) {
        QString error;
        const auto id = m_database.addExternalTrack(track, &error);
        if (id < 0) { setError(error); return; }
        refreshLibrary();
        enqueueTrack(id);
    });
    connect(&m_bilibili, &BilibiliController::trackPlayNext, this, [this](const TrackRecord &track) {
        QString error;
        const auto id = m_database.addExternalTrack(track, &error);
        if (id < 0) { setError(error); return; }
        refreshLibrary();
        playTrackNext(id);
    });
    connect(&m_bilibili, &BilibiliController::tracksEnqueued, this, [this](const QList<TrackRecord> &tracks) {
        if (tracks.isEmpty()) return;
        QList<qint64> ids;
        ids.reserve(tracks.size());
        for (const auto &track : tracks) {
            QString error;
            const auto id = m_database.addExternalTrack(track, &error);
            if (id < 0) { setError(error); return; }
            ids.append(id);
        }
        const bool wasEmpty = m_queueIndex < 0;
        m_queueIds.append(ids);
        if (wasEmpty) m_queueIndex = 0;
        resetShuffleRound();
        refreshLibrary();
        persistQueue();
        emit queueChanged();
        if (wasEmpty) emit currentTrackChanged();
        emit userMessage(tr("Added %1 songs to queue").arg(ids.size()));
    });
    connect(&m_bilibili, &BilibiliController::resolved, this,
        [this](qint64 id, const MusicProviders::PlaybackSource &source) {
            if (id != currentTrackId() || id != m_resolvingTrackId) return;
            m_streamMetadataTrackId = id; m_streamAvailability = "full";
            m_streamAvailabilityConfirmed = true; m_streamDurationMs = 0;
            m_streamQuality = source.quality; m_providerStatus = QStringLiteral("Bilibili · AAC");
            // Resolution is complete; the engine now owns the bounded buffering deadline.
            m_trackTimeout.stop();
            loadPreparedTrack(source.url, source.userAgent, source.referer);
            persistPlaybackPosition(); emit durationChanged(); emit playbackStatusChanged();
        });
    connect(&m_bilibili, &BilibiliController::failed, this, [this](qint64 id, const QString &error) {
        if (id != currentTrackId() || id != m_resolvingTrackId) return;
        m_providerStatus = error; schedulePlaybackFailure(error); emit playbackStatusChanged();
    });
}

void MusicController::saveBilibiliDetailAsPlaylist(bool collection) {
    if (!m_ready) return;
    const auto tracks = m_bilibili.detailTracks(collection);
    if (tracks.isEmpty()) return;
    const QString name = m_bilibili.detailPlaylistName(collection).trimmed();
    if (name.isEmpty()) return;
    QString error;
    const qint64 playlistId = m_database.createPlaylist(name, &error);
    if (playlistId < 0) { setError(error); return; }
    int saved = 0;
    for (const auto &track : tracks) {
        if (m_database.saveTrackToPlaylist(playlistId, track, &error) < 0) {
            setError(error);
            break;
        }
        ++saved;
    }
    refreshLibrary();
    emit userMessage(tr("Saved %1 tracks to playlist \"%2\"").arg(saved).arg(name));
}
