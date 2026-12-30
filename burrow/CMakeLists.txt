cmake_minimum_required(VERSION 3.21)
project(burrow CXX)
set(CMAKE_CXX_STANDARD 20)
if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Release)
endif()
# The Rust side; another folder with the same ABI can stand in for it.
set(BURROW_CORE ${CMAKE_SOURCE_DIR}/core CACHE PATH "crate that builds libburrow_core.a")
find_package(Qt6 REQUIRED COMPONENTS Quick)
qt_standard_project_setup(REQUIRES 6.5)
add_custom_target(core COMMAND cargo build --release --offline --target-dir ${CMAKE_BINARY_DIR}/cargo WORKING_DIRECTORY ${BURROW_CORE}
  BYPRODUCTS ${CMAKE_BINARY_DIR}/cargo/release/libburrow_core.a)
qt_add_qml_module(burrow URI Burrow VERSION 1.0 PLUGIN_TARGET burrow
  SOURCES qml/world.h qml/world.cpp qml/picture.h qml/picture.cpp
  OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/import/Burrow)
target_include_directories(burrow PRIVATE qml)
add_dependencies(burrow core)
# Public Qt only, so a Qt update does not need a rebuild.
target_link_libraries(burrow PRIVATE Qt6::Quick ${CMAKE_BINARY_DIR}/cargo/release/libburrow_core.a)
# relink when only the Rust side changed
set_target_properties(burrow PROPERTIES LINK_DEPENDS ${CMAKE_BINARY_DIR}/cargo/release/libburrow_core.a)
