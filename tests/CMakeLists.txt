include_directories(BEFORE ${PROJECT_SOURCE_DIR}/include)

add_executable(test_airsea EXCLUDE_FROM_ALL
               test_airsea.F90
              )
target_link_libraries(test_airsea PRIVATE util airsea input_manager)

add_executable(test_albedo EXCLUDE_FROM_ALL
               test_albedo.F90
              )
target_link_libraries(test_albedo PRIVATE util airsea input_manager)

add_executable(test_bulk EXCLUDE_FROM_ALL
               test_bulk.F90
              )
target_link_libraries(test_bulk PRIVATE util airsea input_manager)

add_executable(test_eqstate EXCLUDE_FROM_ALL
               test_eqstate.F90
              )
target_link_libraries(test_eqstate PRIVATE util gsw_static)

add_executable(test_time EXCLUDE_FROM_ALL
               test_time.F90
              )
target_link_libraries(test_time PRIVATE util)

add_executable(test_turbulence_columns EXCLUDE_FROM_ALL
               test_turbulence_columns.F90
              )
target_link_libraries(test_turbulence_columns PRIVATE turbulence util yaml)

add_custom_target(gotm_tests)
add_dependencies(gotm_tests test_airsea test_albedo test_eqstate test_time test_turbulence_columns)

set_property(TARGET gotm_tests test_airsea test_albedo test_bulk test_eqstate test_time test_turbulence_columns PROPERTY FOLDER tests)

# ctest (or ctest --preset <name>) runs them; build them first: cmake --build <build> --target gotm_tests.
# test_eqstate and test_turbulence_columns check their results; the others pass when they run through.
foreach(_t test_airsea test_albedo test_eqstate test_time test_turbulence_columns)
  add_test(NAME ${_t} COMMAND ${_t})
endforeach()

# GSW's own checks (extern/gsw/test, registered there) are built with gotm_tests too
foreach(_t gsw_poly_check.x gsw_check_functions.x gsw_poly_check gsw_check_functions)
  if(TARGET ${_t})
    add_dependencies(gotm_tests ${_t})
  endif()
endforeach()

# ... but not run in Debug builds: with floating-point traps (CI's debug job) they stop in
# GSW's own code (gsw_poly_check, gsw_check_functions), which GOTM does not change.
# CTestCustom.cmake in the build folder is read by ctest (KB 2026-12-20).
if(CMAKE_BUILD_TYPE STREQUAL "Debug")
  file(WRITE "${CMAKE_BINARY_DIR}/CTestCustom.cmake"
       "# written by tests/CMakeLists.txt: GSW's checks are not run in Debug builds\n"
       "set(CTEST_CUSTOM_TESTS_IGNORE \${CTEST_CUSTOM_TESTS_IGNORE} gsw_poly_check gsw_check_functions)\n")
else()
  file(REMOVE "${CMAKE_BINARY_DIR}/CTestCustom.cmake")
endif()
