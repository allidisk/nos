cmake_minimum_required(VERSION 3.25)
project(nos-market CXX)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_AUTOMOC ON)
find_package(Qt6 REQUIRED COMPONENTS Core Gui Qml Quick Network Concurrent)
find_package(AppStreamQt 1.0 REQUIRED)
find_package(PkgConfig REQUIRED)
pkg_check_modules(FLATPAK REQUIRED IMPORTED_TARGET flatpak)

set(ENGINE src/flatpak.cpp src/flatpak.h src/catalog.cpp src/catalog.h src/native.cpp src/native.h)
add_executable(nos-market src/main.cpp ${ENGINE})
qt_add_resources(nos-market ui PREFIX /market BASE qml FILES
  qml/Main.qml qml/AppCard.qml qml/AppIcon.qml qml/Shelf.qml qml/HomePage.qml qml/ListPage.qml qml/DetailPage.qml qml/InstalledPage.qml qml/GetButton.qml
  qml/NativePage.qml qml/NativeDetail.qml qml/NativeButton.qml)
# GLib uses the word "signals", which Qt would otherwise redefine.
target_compile_definitions(nos-market PRIVATE QT_NO_KEYWORDS)
target_link_libraries(nos-market PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::Network Qt6::Concurrent AppStreamQt PkgConfig::FLATPAK)
install(TARGETS nos-market DESTINATION bin)
