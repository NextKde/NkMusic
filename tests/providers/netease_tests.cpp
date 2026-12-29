#include "netease/NeteaseClient.h"
#include "netease/NeteaseCrypto.h"

#include <QJsonDocument>
#include <QJsonObject>
#include <QtTest/QtTest>

using namespace MusicProviders::Netease;

class NeteaseTests : public QObject {
    Q_OBJECT
private slots:
    void encodesFormParametersLikeUrlSearchParams() {
        const QByteArray encoded = formUrlEncode({
            {QStringLiteral("a"), QStringLiteral("hello world")},
            {QStringLiteral("b"), QStringLiteral("[1,2]")},
            {QStringLiteral("c"), QStringLiteral("a+b/c=d~e*f-g_h.i")},
        });
        QCOMPARE(encoded, QByteArray("a=hello+world&b=%5B1%2C2%5D&c=a%2Bb%2Fc%3Dd%7Ee*f-g_h.i"));
    }

    void parsesAndFormatsCookies() {
        const auto parsed = parseCookies(QStringLiteral("MUSIC_U=abc=123; __csrf=xyz ; empty=; =bad"));
        QCOMPARE(parsed.value(QStringLiteral("MUSIC_U")), QStringLiteral("abc=123"));
        QCOMPARE(parsed.value(QStringLiteral("__csrf")), QStringLiteral("xyz"));
        QVERIFY(parsed.contains(QStringLiteral("empty")));
        QVERIFY(!parsed.contains(QString()));
        const QString formatted = formatCookies({{QStringLiteral("a"), QStringLiteral("1+2")}});
        QCOMPARE(formatted, QStringLiteral("a=1%2B2"));
    }

    void matchesWeapiGoldenVector() {
        const QByteArray json = R"({"limit":12,"total":true,"n":1000,"e_r":false,"csrf_token":""})";
        const WeapiPayload out = weapiEncrypt(json, QByteArray("AbCdEfGhIjKlMnOp"));
        QVERIFY(out.ok);
        QCOMPARE(out.params, QByteArray("g6AOnxB6mOyxHGxWl5naWJK1UP0meGrWNr/N48Ls5CBwtDIyssuF/4QjB9kxoxSmMJ8e/4micX971d24v9/kM6dcBNHNYdiIkaLHtLsyuZgGEe+aTzUwZ222pQYWEfh8"));
        QCOMPARE(out.encSecKey, QByteArray("aaed69aed9104b003aac024b0bd6db96a3c47226fe4b93ee57f8e4b49b7255a901e3cc4c675d1e358a8ceead84d1b0f079bfe02f10745216ed50961a5ebfd946c20f1698586a4d692ba4b932d1f0618f230d9b27ca10ee557ec9bab3d9cb8f14e2a97adbd67b237ec377f2375896f886bb86407acd611eb15aca2ea729902133"));
    }

    void matchesEapiEncryptAndDecryptGoldenVectors() {
        const QString uri = QStringLiteral("/api/cloudsearch/pc");
        const QByteArray json = R"({"s":"hello world","type":1,"limit":30,"offset":0,"total":true})";
        const EapiPayload out = eapiEncrypt(uri, json);
        QVERIFY(out.ok);
        QCOMPARE(out.params, QByteArray("2B5D64177AA6460FBAA3DCB1285E28954BBB4F7556E09B0FB25750F12398BB501D12D1F34082E329611767A1D48317F35B5BDD5E8C91C79ED53C42E8CD90B9D392AA18F354FEEE7669E2901A8CF6B3E59C943659028BC5B9EA447F65E461467301171188D9D900CE607D594D38A9B8A99B1FCC1D029FD1F8E4D22E1AB2096B8FBE2D8C06490FA4B2EFE3514382938F56"));

        bool ok = false;
        const QJsonObject plain = eapiDecryptResponse(
            QByteArray::fromHex("17A43755418DB77559F13B72944EB1AA38772FB7C889FFD82E260BAD5510FDD689E719BE512C2592A041053CDCB5CFC3B14AC16C7B0D48E5B0853A01A57C8CE6"),
            false, &ok);
        QVERIFY(ok);
        QCOMPARE(plain.value(QStringLiteral("code")).toInt(), 200);
        QCOMPARE(plain.value(QStringLiteral("result")).toObject().value(QStringLiteral("name")).toString(), QStringLiteral("测试"));

        ok = false;
        const QJsonObject gz = xeapiDecryptResponse(
            QByteArray::fromHex("CE31FB563B323757BABEC700DBC62DBE56EF71D184950E2B3E13C247FEC2F7879BE124A2F1C79B741225F1599A752F2CDAEF57CF31761B132FEE54C90D349C1685712FA07F1C6F488D493AF9DCF36D53"),
            &ok);
        QVERIFY(ok);
        QCOMPARE(gz.value(QStringLiteral("code")).toInt(), 200);
        QCOMPARE(gz.value(QStringLiteral("result")).toObject().value(QStringLiteral("name")).toString(), QStringLiteral("测试"));
    }

    void matchesXeapiGoldenVectors() {
        QCOMPARE(xeapiSign(QStringLiteral("1700000000000"), QStringLiteral("1234567890123456")),
                 QByteArray("AfwKXk83sQ/wAKzoswSsn7/DgRvQ6zfI4O5eOSKnkIA="));

        bool keyOk = false;
        const XeapiPublicKey pubState = xeapiDecryptPublicKey(
            QStringLiteral("ufUxzougwqYgwoZgg/NKObvEDCo6qovHRapfwo/WizFyjDuobQ9p5n2XjCCPampJ6pQ9m1CNdeUNhMACv6HQs9mFou17W8t9fRH6TQYhi2h8D2btCq2Hh20aJrAce//KlnfO9LtFmPOWCQT4ZdqSyA=="),
            &keyOk);
        QVERIFY(keyOk);
        QCOMPARE(pubState.version, QStringLiteral("v2"));
        QCOMPARE(pubState.publicKey, QStringLiteral("beq78nZRaMY7keHF37gOiVjiNfcgh8vP2/yessqn4kA="));
        QCOMPARE(pubState.sk, QStringLiteral("test-sk-value"));

        const QList<QPair<QString, QString>> form{
            {QStringLiteral("ids"), QStringLiteral("[5257138]")},
            {QStringLiteral("level"), QStringLiteral("standard")},
            {QStringLiteral("encodeType"), QStringLiteral("flac")},
        };
        XeapiOptions opts;
        opts.publicKeyState = pubState;
        opts.os = QStringLiteral("android");

        QCOMPARE(buildXeapiPlaintext(QStringLiteral("/api/song/enhance/player/url/v1"), form, opts),
                 QByteArray(R"({"content":"ids=%5B5257138%5D&level=standard&encodeType=flac","queryString":"e_r=true"})"));

        XeapiTestOverrides ov;
        ov.dynamicKey = QByteArray::fromHex("0123456789abcdef0123456789abcdef");
        ov.midRandom = QByteArray::fromHex("0f1e2d3c4b5a69788796a5b4c3d2e1f0");
        ov.ephemeralPrivKey = QByteArray::fromHex("00addf2fa22bc712d0eec3eb5a70bbed236c7059c9339c51f8a8fc371282ad4e");
        ov.gcmIv = QByteArray::fromHex("00112233445566778899aabb");

        const XeapiPayload enc = xeapiEncrypt(QStringLiteral("/api/song/enhance/player/url/v1"), form, opts, &ov);
        QVERIFY(enc.ok);
        QCOMPARE(enc.c, QByteArray("FwvtE79HBkYNyAP83xE_GUzMTwlf4NVfgWSDQKjvjtSAAI2T6_ClDlF_1hX1snuQAxY_hFY1YgQs5n7MEr5s3UpyAzUKhIQYLwvMLwGaNOyTm_xoXym_HN7gmJ460SR_sU1Mox8Jmop5hIbaVkeE3Q77a_7ZO00eohI7pNsHX_Y"));
        QCOMPARE(enc.s, QByteArray("l3D/TeomcXqECtepypEvIssJ/H4MquaoQk0X4xQFKmkAESIzRFVmd4iZqruUzaoPZHfHdqxRQXLZf2srgeDZ/Js+OPp2PqwQukDiChYD6P/ai3JQdHWiDDEl/6nxUu0B80V4VdYw1ahSLA=="));
        QCOMPARE(enc.r, QByteArray("TbYK7/8G8ifzgfswI94nfA=="));

        opts.sessionId = QStringLiteral("sess-42");
        opts.sessionKey = QByteArray("0123456789abcdef"); // triggers activeSessionKey branch for R (16-byte AES-128-ECB)
        const XeapiPayload encSess = xeapiEncrypt(QStringLiteral("/api/song/enhance/player/url/v1"), form, opts, &ov);
        QVERIFY(encSess.ok);
        QCOMPARE(encSess.r, QByteArray("8TxFHdIs3Jdb3jrtV7NmhQ=="));

        // Server-issued x-encr-sskey can be 32 bytes (AES-256-ECB).
        opts.sessionKey = QByteArray("0123456789abcdef0123456789abcdef");
        const XeapiPayload encSess32 = xeapiEncrypt(QStringLiteral("/api/song/enhance/player/url/v1"), form, opts, &ov);
        QVERIFY(encSess32.ok);
        QVERIFY(!encSess32.c.isEmpty());
        QVERIFY(!encSess32.s.isEmpty());
        QCOMPARE(encSess32.r, QByteArray("8TxFHdIs3Jdb3jrtV7NmhQ=="));
    }

    void guardsUnauthenticatedActionsAndSessionRestore() {
        NeteaseClient client;
        QJsonObject restoreResp;
        client.dispatch(QStringLiteral("sessionRestore"), {{QStringLiteral("cookie"), QString()}},
            [&](const QJsonObject &r) { restoreResp = r; });
        QVERIFY(restoreResp.value(QStringLiteral("ok")).toBool());
        QCOMPARE(client.pendingCount(), 0);

        for (const QString &action : {QStringLiteral("discoveryDailySongs"), QStringLiteral("discoveryDailyPlaylists"), QStringLiteral("personal")}) {
            QJsonObject resp;
            client.dispatch(action, {}, [&](const QJsonObject &r) { resp = r; });
            QVERIFY(!resp.value(QStringLiteral("ok")).toBool());
            QCOMPARE(resp.value(QStringLiteral("category")).toString(), QStringLiteral("auth"));
        }
        QCOMPARE(client.pendingCount(), 0);

        const quint64 epochBefore = client.authEpoch();
        client.setSessionCookie(QStringLiteral("MUSIC_U=dummy"));
        QVERIFY(client.authEpoch() > epochBefore);
        QVERIFY(client.sessionCookie().contains(QStringLiteral("MUSIC_U=dummy")));
    }
};

QTEST_MAIN(NeteaseTests)
#include "netease_tests.moc"
