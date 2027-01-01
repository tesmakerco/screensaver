cmake_minimum_required(VERSION 3.21)
project(wallbox CXX)
set(CMAKE_CXX_STANDARD 20)
if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Release)
endif()
find_package(Qt6 REQUIRED COMPONENTS Quick)
qt_standard_project_setup(REQUIRES 6.5)
qt_add_qml_module(wallbox URI Wallbox VERSION 1.0 PLUGIN_TARGET wallbox
  SOURCES box.h box.cpp item.h item.cpp
  OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/import/Wallbox)
qt_add_resources(wallbox prelude PREFIX /box FILES prelude.js)
target_link_libraries(wallbox PRIVATE Qt6::Quick)
# The checker: the same box without a screen.
qt_add_executable(wallpaper-check check.cpp box.h box.cpp)
qt_add_resources(wallpaper-check prelude2 PREFIX /box FILES prelude.js)
target_link_libraries(wallpaper-check PRIVATE Qt6::Qml Qt6::Gui)
