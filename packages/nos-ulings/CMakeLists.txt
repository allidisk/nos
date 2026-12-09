cmake_minimum_required(VERSION 3.25)
project(nos-ulings CXX)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_AUTOMOC ON)
find_package(Qt6 REQUIRED COMPONENTS Core Gui Qml Quick Quick3D Svg)
option(STUDIO "Build Uling Studio" ON)

# Nos.Ulings, for any program that shows Ulings
add_library(nosulings MODULE plugin/ulings.cpp)
target_link_libraries(nosulings PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::Quick3D Qt6::Svg)
install(TARGETS nosulings DESTINATION lib/qt6/qml/Nos/Ulings)
install(FILES plugin/qmldir qml/Uling.qml qml/UlingView.qml DESTINATION lib/qt6/qml/Nos/Ulings)

# Uling Studio
if(STUDIO)
  find_package(Qt6 REQUIRED COMPONENTS DBus)
  add_executable(nos-uling-studio studio/main.cpp)
  qt_add_resources(nos-uling-studio ui PREFIX /studio BASE studio FILES studio/Main.qml)
  target_link_libraries(nos-uling-studio PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::DBus)
  install(TARGETS nos-uling-studio DESTINATION bin)
endif()
