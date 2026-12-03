cmake_minimum_required(VERSION 3.25)
project(nos-controllers CXX)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_AUTOMOC ON)
find_package(Qt6 REQUIRED COMPONENTS Core DBus Qml)
find_package(PkgConfig REQUIRED)
pkg_check_modules(EVDEV REQUIRED IMPORTED_TARGET libevdev libudev)

add_library(nospads MODULE plugin/pads.cpp)
target_link_libraries(nospads PRIVATE Qt6::Core Qt6::Qml PkgConfig::EVDEV)
install(TARGETS nospads DESTINATION lib/qt6/qml/Nos/Pads)
install(FILES plugin/qmldir DESTINATION lib/qt6/qml/Nos/Pads)

add_executable(nos-joypair src/joypair.cpp)
target_link_libraries(nos-joypair PRIVATE Qt6::Core PkgConfig::EVDEV)
install(TARGETS nos-joypair DESTINATION lib/nos)

pkg_check_modules(XKB REQUIRED IMPORTED_TARGET xkbcommon)
add_executable(nos-padnav src/padnav.cpp)
target_link_libraries(nos-padnav PRIVATE Qt6::Core Qt6::DBus PkgConfig::EVDEV PkgConfig::XKB)
install(TARGETS nos-padnav DESTINATION lib/nos)

# Not installed: makes pretend controllers for trying this in a computer with none (build/test-pads.sh).
option(TESTS "Build the pretend controllers" OFF)
if(TESTS)
  add_executable(fakepad test/fakepad.cpp)
  target_link_libraries(fakepad PRIVATE PkgConfig::EVDEV)
endif()
