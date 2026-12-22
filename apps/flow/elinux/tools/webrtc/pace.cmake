find_package(Python3 REQUIRED COMPONENTS Interpreter)
get_target_property(plugin_dir flutter_webrtc_plugin SOURCE_DIR)
get_target_property(renderer_sources flutter_webrtc_plugin SOURCES)
set(renderer "../common/cpp/src/flutter_video_renderer.cc")
if(NOT renderer IN_LIST renderer_sources)
  message(FATAL_ERROR "Unexpected flutter_webrtc source list for texture pacing")
endif()
set(paced_renderer "${CMAKE_CURRENT_BINARY_DIR}/vision_paced_renderer.cc")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${CMAKE_CURRENT_LIST_DIR}/pace.py" "${plugin_dir}/${renderer}")
execute_process(
  COMMAND "${Python3_EXECUTABLE}" "${CMAKE_CURRENT_LIST_DIR}/pace.py"
          "${plugin_dir}/${renderer}" "${paced_renderer}"
  RESULT_VARIABLE pacing_result)
if(NOT pacing_result EQUAL 0)
  message(FATAL_ERROR "Could not generate the paced WebRTC renderer")
endif()
list(REMOVE_ITEM renderer_sources "${renderer}")
list(APPEND renderer_sources "${paced_renderer}")
set_property(TARGET flutter_webrtc_plugin PROPERTY SOURCES "${renderer_sources}")
