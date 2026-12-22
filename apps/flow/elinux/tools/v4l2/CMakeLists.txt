cmake_minimum_required(VERSION 3.15)
project(vision_v4l2 LANGUAGES CXX)

find_path(AVCODEC_INCLUDE_DIR libavcodec/avcodec.h REQUIRED)
find_path(AVUTIL_INCLUDE_DIR libavutil/avutil.h REQUIRED)
find_library(AVCODEC_LIBRARY avcodec REQUIRED)
find_library(AVUTIL_LIBRARY avutil REQUIRED)

add_library(vision_v4l2 SHARED vision_v4l2.cc)
target_compile_features(vision_v4l2 PRIVATE cxx_std_17)
target_compile_options(vision_v4l2 PRIVATE -Wall -Wextra -Werror)
target_include_directories(vision_v4l2 PRIVATE "${AVCODEC_INCLUDE_DIR}" "${AVUTIL_INCLUDE_DIR}")
target_link_libraries(vision_v4l2 PRIVATE "${AVCODEC_LIBRARY}" "${AVUTIL_LIBRARY}")
set_target_properties(vision_v4l2 PROPERTIES CXX_VISIBILITY_PRESET hidden
  VISIBILITY_INLINES_HIDDEN ON)
target_link_options(vision_v4l2 PRIVATE -Wl,-z,defs)

if(CMAKE_SOURCE_DIR STREQUAL PROJECT_SOURCE_DIR)
  add_executable(v4l2_smoke smoke.cc)
  target_compile_features(v4l2_smoke PRIVATE cxx_std_17)
  target_link_libraries(v4l2_smoke PRIVATE vision_v4l2)
else()
  install(TARGETS vision_v4l2 LIBRARY DESTINATION "${INSTALL_BUNDLE_LIB_DIR}")
endif()
