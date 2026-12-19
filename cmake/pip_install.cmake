# Targets that build and install the Python package from this build:
#
#   cmake --build build/<preset> --target pip_install    pip install --no-build-isolation -e .
#   cmake --build build/<preset> --target pip_wheel      pip wheel into <build>/dist
#
# pip gets this build's compilers and GOTM switches (every GOTM_USE_*), so the package has
# the same components as the build it is made from. Its own CMake build goes to
# ${GOTM_BUILD_ROOT}/py/{wheel_tag}, next to the presets (pyproject.toml: build/py/...).
# The Python is the one CMake finds first (an active conda environment, or
# -DPython3_EXECUTABLE=...); pip with --no-build-isolation needs the build dependencies
# there already (scikit-build-core, numpy, cython).

find_package(Python3 COMPONENTS Interpreter QUIET)
if(NOT Python3_Interpreter_FOUND)
  message(STATUS "pip_install, pip_wheel: no Python found (targets not made)")
  return()
endif()

set(_pip_args
    --no-build-isolation
    "-Cbuild-dir=${GOTM_BUILD_ROOT}/py/{wheel_tag}"
    "-Ccmake.define.CMAKE_Fortran_COMPILER=${CMAKE_Fortran_COMPILER}")
# The Python extension needs C as well. This build is Fortran only, so take the gcc next to
# its gfortran (conda's with conda's), unless C is enabled here or CC is set.
if(CMAKE_C_COMPILER)
  list(APPEND _pip_args "-Ccmake.define.CMAKE_C_COMPILER=${CMAKE_C_COMPILER}")
elseif(NOT DEFINED ENV{CC})
  get_filename_component(_fc_dir "${CMAKE_Fortran_COMPILER}" DIRECTORY)
  foreach(_cc IN ITEMS gcc gcc.exe)
    if(EXISTS "${_fc_dir}/${_cc}")
      list(APPEND _pip_args "-Ccmake.define.CMAKE_C_COMPILER=${_fc_dir}/${_cc}")
      break()
    endif()
  endforeach()
endif()
get_cmake_property(_cache CACHE_VARIABLES)
foreach(_v IN LISTS _cache)
  if(_v MATCHES "^GOTM_USE_")
    list(APPEND _pip_args "-Ccmake.define.${_v}=${${_v}}")
  endif()
endforeach()

add_custom_target(pip_install
  COMMAND "${Python3_EXECUTABLE}" -m pip install ${_pip_args} -e "${CMAKE_CURRENT_SOURCE_DIR}"
  COMMENT "pip install -e ${CMAKE_CURRENT_SOURCE_DIR} (${Python3_EXECUTABLE})"
  USES_TERMINAL VERBATIM)
add_custom_target(pip_wheel
  COMMAND "${Python3_EXECUTABLE}" -m pip wheel ${_pip_args} --no-deps
          -w "${CMAKE_CURRENT_BINARY_DIR}/dist" "${CMAKE_CURRENT_SOURCE_DIR}"
  COMMENT "pip wheel ${CMAKE_CURRENT_SOURCE_DIR} into ${CMAKE_CURRENT_BINARY_DIR}/dist"
  USES_TERMINAL VERBATIM)
set_property(TARGET pip_install pip_wheel PROPERTY FOLDER python)
