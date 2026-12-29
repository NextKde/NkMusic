#pragma once

#include "MusicTypes.h"

#include "providers/NetworkAccessManager.h"
#include <QObject>
#include <QVariantList>

class QNetworkReply;

class LyricsService final : public QObject {
    Q_OBJECT

public:
    explicit LyricsService(QString cachePath, QObject *parent = nullptr);

    QVariantList lines() const;
    int currentLineIndex() const;
    qint64 loadedTrackId() const;
    bool loading() const;
    QString errorMessage() const;
    bool hasTranslation() const;
    bool hasRomanization() const;
    bool synced() const;
    QString sourceLabel() const;
    int offsetMs() const;

    bool load(const TrackRecord &track);
    void beginExternalLoad(qint64 trackId);
    void setPositionMs(qint64 positionMs);
    void setOffsetMs(int offsetMs);
    void setProviderLyrics(qint64 trackId, const QString &lrc, const QString &tlyric,
                           const QString &romalrc, const QString &sourceLabel,
                           const QString &error);
    void setProviderLyrics(qint64 trackId, const QString &text, const QString &error);
    void saveCachedMatch(const TrackRecord &track, const QString &lrc,
                         const QString &tlyric, const QString &romalrc,
                         const QString &sourceLabel);
    void setUnavailableError(qint64 trackId, const QString &message);

    static QVariantList parseLyrics(const QString &lrc, const QString &tlyric = {},
                                    const QString &romalrc = {}, bool *syncedOut = nullptr);
    static QVariantList parseLrc(const QString &text);
    static QString cleanSearchQuery(const QString &title, const QString &artist,
                                    bool artistIsUploader);

signals:
    void lyricsChanged();
    void currentLineChanged();
    void loadingChanged();
    void errorMessageChanged();
    void offsetChanged();

private:
    void loadOnline(const TrackRecord &track);
    bool loadCachedMatch(const TrackRecord &track);
    void applyLyrics(const QString &lrc, const QString &tlyric = {},
                     const QString &romalrc = {}, const QString &sourceLabel = {},
                     const QString &error = {});
    void writeJsonCache(const QString &path, const QString &lrc, const QString &tlyric,
                        const QString &romalrc, const QString &sourceLabel) const;
    bool readJsonCache(const QString &path, QString *lrc, QString *tlyric,
                       QString *romalrc, QString *sourceLabel) const;
    void setLoading(bool loading);
    void setError(const QString &message);
    QString cacheFile(const TrackRecord &track) const;
    QString legacyCacheFile(const TrackRecord &track) const;
    QString matchCacheFile(const TrackRecord &track) const;

    QString m_cachePath;
    QVariantList m_lines;
    MusicProviders::NetworkAccessManager m_network;
    QNetworkReply *m_reply = nullptr;
    QString m_errorMessage;
    QString m_sourceLabel;
    quint64 m_generation = 0;
    qint64 m_loadedTrackId = -1;
    qint64 m_lastPositionMs = 0;
    int m_currentLineIndex = -1;
    int m_offsetMs = 0;
    bool m_loading = false;
    bool m_hasTranslation = false;
    bool m_hasRomanization = false;
    bool m_synced = true;
};
