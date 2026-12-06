cmake_minimum_required(VERSION 3.25)
project(nos-shell-plugin C CXX)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_AUTOMOC ON)
find_package(ECM REQUIRED NO_MODULE)
list(APPEND CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
find_package(Qt6 REQUIRED COMPONENTS Core Gui Qml Quick DBus WaylandClient)
find_package(KF6GlobalAccel REQUIRED)
find_package(PlasmaWaylandProtocols REQUIRED)

# Nos.Core is loaded by the shell and by KWin (window frames), so it must not touch Wayland.
add_library(noscore MODULE core.cpp users.h chime.h reel.h folder.h printers.h)
target_link_libraries(noscore PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::DBus)
install(TARGETS noscore DESTINATION lib/qt6/qml/Nos/Core)

# Nos.Windows is for the shell only.
add_library(noswindows MODULE windows.cpp)
qt6_generate_wayland_protocol_client_sources(noswindows FILES ${PLASMA_WAYLAND_PROTOCOLS_DIR}/plasma-window-management.xml)
target_link_libraries(noswindows PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::WaylandClient KF6::GlobalAccel)
install(TARGETS noswindows DESTINATION lib/qt6/qml/Nos/Windows)
