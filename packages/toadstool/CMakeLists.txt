cmake_minimum_required(VERSION 3.25)
project(toadstool CXX)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_AUTOMOC ON)
find_package(ECM REQUIRED NO_MODULE)
list(APPEND CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
find_package(Qt6 REQUIRED COMPONENTS Core Gui Qml Quick Widgets)
find_package(KF6KIO REQUIRED)
find_package(KF6CoreAddons REQUIRED)
find_package(KF6Solid REQUIRED)
find_package(KF6Service REQUIRED)

add_executable(toadstool src/main.cpp src/engine.cpp src/engine.h src/foldermodel.cpp src/foldermodel.h)
qt_add_resources(toadstool ui PREFIX /toadstool BASE qml FILES
  qml/Main.qml qml/Sidebar.qml qml/TopBar.qml qml/FileCell.qml qml/FileRow.qml qml/FilePicture.qml
  qml/ActionBar.qml qml/Menu.qml qml/Question.qml qml/Jobs.qml qml/RoundButton.qml)
target_link_libraries(toadstool PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::Widgets
  KF6::KIOCore KF6::KIOGui KF6::KIOWidgets KF6::CoreAddons KF6::Solid KF6::Service)
install(TARGETS toadstool DESTINATION bin)

# Not installed. Build with -DTESTS=ON and run inside a session (see build/test-toadstool.sh).
option(TESTS "Build the operations test" OFF)
if(TESTS)
  add_executable(operations test/operations.cpp src/engine.cpp src/engine.h src/foldermodel.cpp src/foldermodel.h)
  target_link_libraries(operations PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Widgets KF6::KIOCore KF6::KIOGui KF6::KIOWidgets KF6::CoreAddons KF6::Solid KF6::Service)
endif()
