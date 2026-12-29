cmake_minimum_required(VERSION 3.21)
project(KMusic VERSION 0.2.1 LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
include(GNUInstallDirs)
find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Qml Quick QuickControls2 QuickDialogs2 Concurrent DBus Network Sql)
find_package(PkgConfig REQUIRED)
find_package(Qt6Keychain REQUIRED)
pkg_check_modules(MUSIC_QRENCODE REQUIRED IMPORTED_TARGET libqrencode)
pkg_check_modules(MUSIC_GSTREAMER REQUIRED IMPORTED_TARGET gstreamer-1.0 gstreamer-audio-1.0 gstreamer-pbutils-1.0)
pkg_check_modules(MUSIC_TAGLIB REQUIRED IMPORTED_TARGET taglib>=1.12)
qt_standard_project_setup(REQUIRES 6.8)
if(NOT EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/vendor/nextkdeAppDemo/shared/qml/CMakeLists.txt")
    message(FATAL_ERROR "Missing bundled Kos.Ui source; use a complete KMusic checkout")
endif()
add_subdirectory(vendor/nextkdeAppDemo/shared/qml kos-ui)
add_subdirectory(src/providers)
qt_add_executable(kmusic src/main.cpp
    src/AudioCache.cpp src/AudioCache.h src/MetadataScanner.cpp src/MetadataScanner.h
    src/MusicDatabase.cpp src/MusicDatabase.h src/MusicTypes.h src/MprisService.cpp src/MprisService.h src/SystemTrayService.cpp src/SystemTrayService.h
    src/PlaybackHttpHeaders.cpp src/PlaybackEngine.cpp src/PlaybackEngine.h src/Transcoder.cpp src/Transcoder.h
    src/LxSourceService.cpp src/LxSourceService.h src/LyricsService.cpp src/LyricsService.h
    src/OnlineMusicProvider.cpp src/OnlineMusicProvider.h src/AccountController.cpp src/AccountController.h src/SubsonicProvider.cpp src/SubsonicProvider.h)
set_source_files_properties(qml/MusicColors.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)
qt_add_qml_module(kmusic URI NextKde.Music VERSION 1.0 RESOURCE_PREFIX /qt/qml
    SOURCES src/SidebarBlurAdapter.cpp src/SidebarBlurAdapter.h src/MusicController.cpp src/MusicController.h src/MusicControllerBilibili.cpp src/BilibiliAccountController.cpp src/BilibiliAccountController.h src/BilibiliDiscoveryController.cpp src/BilibiliDiscoveryController.h src/BilibiliLibraryController.cpp src/BilibiliLibraryController.h src/BilibiliController.cpp src/BilibiliController.h src/TrackListModel.cpp src/TrackListModel.h
    QML_FILES qml/MusicSidebarSurface.qml qml/LyricMatchDialog.qml qml/MiniPlayer.qml qml/BilibiliPartsDialog.qml qml/QueueDrawer.qml qml/TrackContextMenu.qml qml/MusicSettingsSwitch.qml qml/MusicContentPopover.qml qml/MusicDialog.qml qml/BilibiliDiscoveryPage.qml qml/BilibiliFeedSection.qml qml/BilibiliPersonalPage.qml qml/BilibiliPage.qml qml/SearchHistory.mjs qml/MusicTextField.qml qml/MediaSourcesPage.qml qml/SettingsPage.qml qml/SearchDialog.qml qml/LocalMusicPage.qml qml/PersonalPage.qml qml/UiLanguage.mjs qml/NavigationHomePage.qml qml/LocalFoldersPage.qml qml/SourceConnectionDialog.qml qml/SourceDemoPage.qml qml/MusicSourceCatalog.mjs qml/CollectionList.qml qml/OnlineAlbumPage.qml qml/AccountDialog.qml qml/MusicColors.qml qml/MusicActionButton.qml qml/MusicNavigationButton.qml qml/MusicSelect.qml qml/Main.qml qml/Artwork.qml qml/AlbumTile.qml qml/DiscoveryPage.qml qml/SongsPage.qml qml/PlayerBar.qml qml/WindowChrome.qml qml/MusicWindowControls.qml qml/NowPlaying.qml qml/OnlinePage.qml
    RESOURCES qml/shaders/rounded_artwork.vert.qsb qml/shaders/rounded_artwork.frag.qsb)
target_include_directories(kmusic PRIVATE src)
target_link_libraries(kmusic PRIVATE kmusic_provider_core)
include(vendor/nextkdeAppDemo/shared/platform/sidebar/KosSidebarBlur.cmake)
kos_add_sidebar_blur(kmusic)
if(TARGET KF6::WindowSystem)
    target_link_libraries(kmusic PRIVATE KF6::WindowSystem)
    set_property(SOURCE src/SidebarBlurAdapter.cpp APPEND PROPERTY COMPILE_DEFINITIONS KMUSIC_HAVE_KWIN_BLUR=1)
endif()
if(TARGET PkgConfig::KOS_SIDEBAR_WAYLAND)
    target_link_libraries(kmusic PRIVATE PkgConfig::KOS_SIDEBAR_WAYLAND)
    set_property(SOURCE src/SidebarBlurAdapter.cpp APPEND PROPERTY COMPILE_DEFINITIONS KMUSIC_HAVE_WAYLAND_CLIENT=1)
endif()
target_link_libraries(kmusic PRIVATE Qt6Keychain::Qt6Keychain PkgConfig::MUSIC_QRENCODE Kos::Ui Kos::UiPlugin Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::QuickControls2 Qt6::QuickDialogs2 Qt6::Concurrent Qt6::DBus Qt6::Network Qt6::Sql PkgConfig::MUSIC_GSTREAMER PkgConfig::MUSIC_TAGLIB)
target_compile_definitions(kmusic PRIVATE MUSIC_VERSION="${PROJECT_VERSION}")
install(TARGETS kmusic RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES data/kmusic.desktop DESTINATION ${CMAKE_INSTALL_DATAROOTDIR}/applications)
install(FILES data/kmusic.svg DESTINATION ${CMAKE_INSTALL_DATAROOTDIR}/icons/hicolor/scalable/apps)
option(KMUSIC_FLATPAK "Install Flatpak application metadata" OFF)
if(KMUSIC_FLATPAK)
    target_compile_definitions(kmusic PRIVATE KMUSIC_FLATPAK)
    string(TIMESTAMP KMUSIC_FLATPAK_BUILD_DATE "%Y-%m-%d" UTC)
    configure_file(packaging/flatpak/org.nextkde.KMusic.metainfo.xml.in
        org.nextkde.KMusic.metainfo.xml @ONLY)
    install(FILES ${CMAKE_CURRENT_BINARY_DIR}/org.nextkde.KMusic.metainfo.xml
        DESTINATION ${CMAKE_INSTALL_DATAROOTDIR}/metainfo)
endif()

# NetEase and Bilibili providers run natively in C++ via kmusic_provider_core.

# Explicitly opt-in integration runner. Uses isolated data paths supplied by the runner.
option(KMUSIC_BUILD_LOCAL_TESTS "Build local-library integration tests" OFF)
if(KMUSIC_BUILD_LOCAL_TESTS)
    qt_add_executable(kmusic_local_tests tests/local_music_integration.cpp
        src/MusicController.cpp src/MusicControllerBilibili.cpp src/BilibiliAccountController.cpp src/BilibiliAccountController.h src/BilibiliDiscoveryController.cpp src/BilibiliDiscoveryController.h src/BilibiliLibraryController.cpp src/BilibiliLibraryController.h src/BilibiliController.cpp src/TrackListModel.cpp src/AudioCache.cpp
        src/MetadataScanner.cpp src/MusicDatabase.cpp src/MprisService.cpp
        src/PlaybackHttpHeaders.cpp src/PlaybackEngine.cpp src/Transcoder.cpp src/LxSourceService.cpp
        src/LyricsService.cpp src/OnlineMusicProvider.cpp src/AccountController.cpp src/SubsonicProvider.cpp)
    target_include_directories(kmusic_local_tests PRIVATE src)
    target_link_libraries(kmusic_local_tests PRIVATE kmusic_provider_core Qt6Keychain::Qt6Keychain
        PkgConfig::MUSIC_QRENCODE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Concurrent
        Qt6::DBus Qt6::Network Qt6::Sql PkgConfig::MUSIC_GSTREAMER PkgConfig::MUSIC_TAGLIB)
    target_compile_definitions(kmusic_local_tests PRIVATE MUSIC_VERSION="${PROJECT_VERSION}")
endif()

option(KMUSIC_BUILD_SUBSONIC_TESTS "Build isolated media-server integration runner" OFF)
if(KMUSIC_BUILD_SUBSONIC_TESTS)
    qt_add_executable(kmusic_subsonic_tests tests/subsonic_integration.cpp
        src/MusicController.cpp src/MusicControllerBilibili.cpp src/BilibiliAccountController.cpp src/BilibiliAccountController.h src/BilibiliDiscoveryController.cpp src/BilibiliDiscoveryController.h src/BilibiliLibraryController.cpp src/BilibiliLibraryController.h src/BilibiliController.cpp src/TrackListModel.cpp src/AudioCache.cpp
        src/MetadataScanner.cpp src/MusicDatabase.cpp src/MprisService.cpp
        src/PlaybackHttpHeaders.cpp src/PlaybackEngine.cpp src/Transcoder.cpp src/LxSourceService.cpp
        src/LyricsService.cpp src/OnlineMusicProvider.cpp src/AccountController.cpp src/SubsonicProvider.cpp)
    target_include_directories(kmusic_subsonic_tests PRIVATE src)
    target_link_libraries(kmusic_subsonic_tests PRIVATE kmusic_provider_core Qt6Keychain::Qt6Keychain
        PkgConfig::MUSIC_QRENCODE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Concurrent
        Qt6::DBus Qt6::Network Qt6::Sql PkgConfig::MUSIC_GSTREAMER PkgConfig::MUSIC_TAGLIB)
    target_compile_definitions(kmusic_subsonic_tests PRIVATE MUSIC_VERSION="${PROJECT_VERSION}")
endif()
option(KMUSIC_TEST_ASAN "Enable address sanitizer for media integration runner" OFF)
if(KMUSIC_BUILD_SUBSONIC_TESTS AND KMUSIC_TEST_ASAN)
    target_compile_options(kmusic_subsonic_tests PRIVATE -fsanitize=address -fno-omit-frame-pointer -g)
    target_link_options(kmusic_subsonic_tests PRIVATE -fsanitize=address)
endif()

# Keep the optional native import outside qmlcachegen for non-NextKde desktops.
qt_add_resources(kmusic "window-control-platform" PREFIX "/kmusic/platform"
    BASE qml FILES qml/NativeWindowControls.qml)

option(KMUSIC_BUILD_WINDOW_TESTS "Build isolated window-control regressions" OFF)
if(KMUSIC_BUILD_WINDOW_TESTS)
    enable_testing()
    find_package(Qt6 REQUIRED COMPONENTS QuickTest)
    qt_add_executable(kmusic_window_tests tests/window-controls/main.cpp)
    qt_add_qml_module(kmusic_window_tests URI MusicWindowTests VERSION 1.0
        QML_FILES qml/MusicWindowControls.qml)
    target_link_libraries(kmusic_window_tests PRIVATE Kos::Ui Kos::UiPlugin Qt6::QuickTest Qt6::QuickControls2)
    target_compile_definitions(kmusic_window_tests PRIVATE QUICK_TEST_SOURCE_DIR="${CMAKE_CURRENT_SOURCE_DIR}/tests/window-controls")
    add_test(NAME window-controls COMMAND kmusic_window_tests)
endif()

option(KMUSIC_BUILD_LYRICS_TESTS "Build LyricsService unit tests" OFF)
if(KMUSIC_BUILD_LYRICS_TESTS)
    enable_testing()
    find_package(Qt6 REQUIRED COMPONENTS Test)
    qt_add_executable(kmusic_lyrics_tests tests/lyrics_tests.cpp src/LyricsService.cpp src/LyricsService.h)
    target_include_directories(kmusic_lyrics_tests PRIVATE src)
    target_link_libraries(kmusic_lyrics_tests PRIVATE kmusic_provider_core Qt6::Core Qt6::Network Qt6::Test PkgConfig::MUSIC_TAGLIB)
    add_test(NAME lyrics-tests COMMAND kmusic_lyrics_tests)
endif()
