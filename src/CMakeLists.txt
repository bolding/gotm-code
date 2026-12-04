cmake_minimum_required(VERSION 3.10)

if(NOT PROJECT_NAME STREQUAL gotm)
  message(
    FATAL_ERROR
      "You are using ${CMAKE_CURRENT_LIST_DIR} as source directory. Please use its parent directory instead."
  )
endif()

# ----------------------------
# Directory wide settings
# ----------------------------

# Common directory for Fortran modules
set(CMAKE_Fortran_MODULE_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/modules")

# Compiler flags
if(${CMAKE_Fortran_COMPILER_ID} STREQUAL "GNU")
  add_definitions(-DGFORTRAN)
  add_compile_options(-ffree-line-length-none)
elseif(${CMAKE_Fortran_COMPILER_ID} STREQUAL "Cray")
  add_compile_options(-N 1023)
elseif(${CMAKE_Fortran_COMPILER_ID} STREQUAL "Intel")
  if(WIN32)
    add_compile_options("$<$<CONFIG:DEBUG>:/Od>")
  endif()
endif()

# Include directories
include_directories("${CMAKE_CURRENT_LIST_DIR}/../include")
include_directories("${CMAKE_CURRENT_BINARY_DIR}/modules")

# Preprocessor definitions
add_definitions(-DFORTRAN95)
if(GOTM_USE_NetCDF)
  add_definitions(-DNETCDF_FMT)
endif()
if(GOTM_USE_FABM)
  add_definitions(-D_FABM_)
endif()
if(GOTM_USE_STIM)
  add_definitions(-D_ICE_)
endif()
if(GOTM_USE_SEAGRASS)
  add_definitions(-D_SEAGRASS_)
endif()

# ----------------------------
# Targets
# ----------------------------

add_subdirectory(${CMAKE_CURRENT_LIST_DIR}/airsea airsea)
add_subdirectory(${CMAKE_CURRENT_LIST_DIR}/util util)
add_subdirectory(${CMAKE_CURRENT_LIST_DIR}/turbulence turbulence)

if(GOTM_USE_FABM)
  add_subdirectory(${CMAKE_CURRENT_LIST_DIR}/fabm fabm)
endif()

if(GOTM_USE_CVMIX)
  add_subdirectory(${CMAKE_CURRENT_LIST_DIR}/cvmix gotm_cvmix)
endif()

if(GOTM_BUILD_LIBRARIES_ONLY)
  return()
endif()

add_subdirectory(${CMAKE_CURRENT_LIST_DIR}/input input)
add_subdirectory(${CMAKE_CURRENT_LIST_DIR}/config config)
add_subdirectory(${CMAKE_CURRENT_LIST_DIR}/observations observations)
add_subdirectory(${CMAKE_CURRENT_LIST_DIR}/meanflow meanflow)
add_subdirectory(${CMAKE_CURRENT_LIST_DIR}/stokes_drift stokes_drift)

if(GOTM_USE_SEAGRASS)
  add_subdirectory(${CMAKE_CURRENT_LIST_DIR}/extras/seagrass seagrass)
endif()

add_subdirectory(${CMAKE_CURRENT_LIST_DIR}/gotm gotmlib)

# Build GOTM executable.
add_executable(gotm_exe ${CMAKE_CURRENT_LIST_DIR}/gotm/main.F90)
set_property(TARGET gotm_exe PROPERTY RUNTIME_OUTPUT_NAME "gotm")
target_link_libraries(gotm_exe PRIVATE gotm)

# Install GOTM executable
install(TARGETS gotm_exe RUNTIME DESTINATION bin)

# Make the installed executable visible on PATH: a symbolic link in GOTM_LINK_DIR to
# <prefix>/bin/gotm. Default: $CONDA_PREFIX/bin in a conda environment, else
# ~/.local/bin (on PATH on most Linux distributions; on macOS add it to PATH).
# Windows: no link by default (it would need the runtime DLLs next to it); add
# <prefix>/bin to PATH, or set GOTM_LINK_DIR to a directory on PATH.
# An existing file that is not a link is never replaced. Empty: no link.
# With DESTDIR the link is made inside DESTDIR and points to the final location.
if(WIN32)
  if(DEFINED ENV{CONDA_PREFIX})
    set(_gotm_link_dir "$ENV{CONDA_PREFIX}/Library/bin")
  else()
    set(_gotm_link_dir "")
  endif()
elseif(DEFINED ENV{CONDA_PREFIX})
  set(_gotm_link_dir "$ENV{CONDA_PREFIX}/bin")
else()
  set(_gotm_link_dir "$ENV{HOME}/.local/bin")
endif()
set(GOTM_LINK_DIR "${_gotm_link_dir}" CACHE PATH
    "Directory on PATH to put a link to the installed gotm executable in (empty: none)")
if(GOTM_LINK_DIR AND NOT SKBUILD)  # not when pip builds the Python package
  install(CODE "
    set(_target \"\${CMAKE_INSTALL_PREFIX}/bin/gotm${CMAKE_EXECUTABLE_SUFFIX}\")
    set(_dir \"\$ENV{DESTDIR}${GOTM_LINK_DIR}\")
    set(_link \"\${_dir}/gotm${CMAKE_EXECUTABLE_SUFFIX}\")
    if(\"\$ENV{DESTDIR}\${_target}\" STREQUAL \"\${_link}\")
      # installed into the link directory itself: nothing to link
    elseif(EXISTS \"\${_link}\" AND NOT IS_SYMLINK \"\${_link}\")
      message(WARNING \"\${_link} exists and is not a link: left alone. GOTM is in \${_target}\")
    else()
      file(MAKE_DIRECTORY \"\${_dir}\")
      file(REMOVE \"\${_link}\")
      execute_process(COMMAND \"\${CMAKE_COMMAND}\" -E create_symlink \"\${_target}\" \"\${_link}\"
                      RESULT_VARIABLE _res)
      if(_res EQUAL 0)
        message(STATUS \"Link: \${_link} -> \${_target}\")
      else()
        message(WARNING \"Could not create the link \${_link}: add \${CMAKE_INSTALL_PREFIX}/bin to PATH\")
      endif()
    endif()
  ")
endif()

install(
  EXPORT gotmConfig
  DESTINATION cmake
  NAMESPACE gotm::)
