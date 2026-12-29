#include "LyricsService.h"

#include <QTemporaryDir>
#include <QtTest>

class LyricsTests final : public QObject {
    Q_OBJECT

private slots:
    void alignsTranslationAndRomanization()
    {
        const QString lrc = QStringLiteral(
            "[00:10.00]夢の続き\n"
            "[00:15.20]君と歩いてく\n");
        const QString tlyric = QStringLiteral(
            "[00:10.18]梦的延续\n"
            "[00:15.05]与你同行\n");
        const QString romalrc = QStringLiteral(
            "[00:10.00]yume no tsuzuki\n"
            "[00:15.20]kimi to aruiteku\n");

        bool synced = false;
        const QVariantList lines = LyricsService::parseLyrics(lrc, tlyric, romalrc, &synced);
        QVERIFY(synced);
        QCOMPARE(lines.size(), 2);

        const QVariantMap first = lines.at(0).toMap();
        QCOMPARE(first.value("timeMs").toLongLong(), 10000LL);
        QCOMPARE(first.value("text").toString(), QStringLiteral("夢の続き"));
        QCOMPARE(first.value("translation").toString(), QStringLiteral("梦的延续"));
        QCOMPARE(first.value("romanization").toString(), QStringLiteral("yume no tsuzuki"));
        QVERIFY(first.value("synced").toBool());

        const QVariantMap second = lines.at(1).toMap();
        QCOMPARE(second.value("timeMs").toLongLong(), 15200LL);
        QCOMPARE(second.value("translation").toString(), QStringLiteral("与你同行"));
        QCOMPARE(second.value("romanization").toString(), QStringLiteral("kimi to aruiteku"));
    }

    void foldsSameTimestampDualLineLrc()
    {
        const QString lrc = QStringLiteral(
            "[00:05.00]Hello world\n"
            "[00:05.00]你好世界\n"
            "[00:09.50]Next line\n");
        bool synced = false;
        const QVariantList lines = LyricsService::parseLyrics(lrc, {}, {}, &synced);
        QVERIFY(synced);
        QCOMPARE(lines.size(), 2);
        QCOMPARE(lines.at(0).toMap().value("text").toString(), QStringLiteral("Hello world"));
        QCOMPARE(lines.at(0).toMap().value("translation").toString(), QStringLiteral("你好世界"));
        QCOMPARE(lines.at(1).toMap().value("text").toString(), QStringLiteral("Next line"));
        QVERIFY(lines.at(1).toMap().value("translation").toString().isEmpty());
    }

    void appliesOffsetTagAndRuntimeOffset()
    {
        const QString lrc = QStringLiteral(
            "[offset:+500]\n"
            "[00:05.00]Line 1\n"
            "[00:10.00]Line 2\n");
        const QVariantList lines = LyricsService::parseLyrics(lrc);
        QCOMPARE(lines.size(), 2);
        // [offset:+500] shifts timestamps 500ms earlier.
        QCOMPARE(lines.at(0).toMap().value("timeMs").toLongLong(), 4500LL);
        QCOMPARE(lines.at(1).toMap().value("timeMs").toLongLong(), 9500LL);

        QTemporaryDir dir;
        QVERIFY(dir.isValid());
        LyricsService service(dir.path());
        TrackRecord track;
        track.id = 42;
        track.source = QStringLiteral("netease");
        track.providerId = QStringLiteral("12345");
        QVERIFY(service.load(track));
        service.setProviderLyrics(42, QStringLiteral("[00:05.00]A\n[00:10.00]B\n"), {}, {}, QStringLiteral("NetEase"), {});
        service.setPositionMs(9600);
        QCOMPARE(service.currentLineIndex(), 0);
        service.setOffsetMs(500);
        QCOMPARE(service.currentLineIndex(), 1);
        service.setOffsetMs(-1000);
        QCOMPARE(service.currentLineIndex(), 0);
    }

    void fallsBackToPlainTextLyrics()
    {
        const QString plain = QStringLiteral(
            "[ti:Test Song]\n"
            "[ar:Artist]\n"
            "First plain line\n\n"
            "Second plain line\n");
        bool synced = true;
        const QVariantList lines = LyricsService::parseLyrics(plain, {}, {}, &synced);
        QVERIFY(!synced);
        QCOMPARE(lines.size(), 2);
        QCOMPARE(lines.at(0).toMap().value("timeMs").toLongLong(), -1LL);
        QCOMPARE(lines.at(0).toMap().value("text").toString(), QStringLiteral("First plain line"));
        QVERIFY(!lines.at(0).toMap().value("synced").toBool());
    }

    void cleansBilibiliTitles()
    {
        QCOMPARE(
            LyricsService::cleanSearchQuery(QStringLiteral("【Ado/中日歌词】《唱》4K无损完整版"), QStringLiteral("Aki惊蛰"), true),
            QStringLiteral("唱"));
        QCOMPARE(
            LyricsService::cleanSearchQuery(QStringLiteral("「R&B神曲」If I Ain't Got You - Alicia Keys [官方MV]"), QStringLiteral("JLRS日落fm"), true),
            QStringLiteral("If I Ain't Got You - Alicia Keys"));
        QCOMPARE(
            LyricsService::cleanSearchQuery(QStringLiteral("【翻唱】醉红尘 (Live 60FPS)"), QStringLiteral("SomeUploader"), true),
            QStringLiteral("醉红尘"));
        QCOMPARE(
            LyricsService::cleanSearchQuery(QStringLiteral("Message (Official Audio)"), QStringLiteral("くるぶっこちゃん"), false),
            QStringLiteral("Message くるぶっこちゃん"));
    }
};

QTEST_MAIN(LyricsTests)
#include "lyrics_tests.moc"
