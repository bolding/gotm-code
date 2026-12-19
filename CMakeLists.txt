cmake_minimum_required(VERSION 3.10)

# In a conda environment, its gfortran (the one that built the environment's netcdf.mod and
# other Fortran modules), not one found first on the PATH (e.g. /usr/bin, another version).
# FC or -DCMAKE_Fortran_COMPILER still decide; an existing build folder keeps its compiler.
# As MBW (d7850a80).
if(DEFINED ENV{CONDA_PREFIX} AND NOT DEFINED CMAKE_Fortran_COMPILER AND NOT DEFINED ENV{FC})
  # Only conda's own compiler (a system gfortran cannot read conda's netcdf.mod)
  foreach(_conda_gfortran IN ITEMS "$ENV{CONDA_PREFIX}/bin/gfortran" "$ENV{CONDA_PREFIX}/Library/bin/gfortran.exe")
    if(EXISTS "${_conda_gfortran}")
      set(CMAKE_Fortran_COMPILER "${_conda_gfortran}")
      break()
    endif()
  endforeach()
endif()

if(NOT PROJECT_NAME STREQUAL gotm)
  project(
    gotm
    VERSION 7.0.0
    LANGUAGES Fortran)
endif()

set(CMAKE_MODULE_PATH ${CMAKE_MODULE_PATH}
                      "${CMAKE_CURRENT_LIST_DIR}/cmake/Modules/")

# Use solution folders in IDEs
set_property(GLOBAL PROPERTY USE_FOLDERS ON)

option(GOTM_BUILD_PYTHON
       "Build the Python front end (normally set by pip/scikit-build-core)" OFF)

# The folder that holds all builds of this source tree: the presets in <root>/<name>,
# pip's build in <root>/py (tools/configure.py, the pip_install target). Default: the
# environment variable GOTM_BUILD_ROOT, else git config gotm.buildroot (for all worktrees
# of a clone, as gotm.cases for the test cases), else build/ in the source tree.
set(_root "${CMAKE_CURRENT_SOURCE_DIR}/build")
if(DEFINED ENV{GOTM_BUILD_ROOT} AND NOT "$ENV{GOTM_BUILD_ROOT}" STREQUAL "")
  set(_root "$ENV{GOTM_BUILD_ROOT}")
else()
  find_package(Git QUIET)
  if(GIT_FOUND)
    execute_process(COMMAND "${GIT_EXECUTABLE}" -C "${CMAKE_CURRENT_SOURCE_DIR}" config gotm.buildroot
                    OUTPUT_VARIABLE _git_root OUTPUT_STRIP_TRAILING_WHITESPACE ERROR_QUIET)
    if(_git_root)
      set(_root "${_git_root}")
    endif()
  endif()
endif()
set(GOTM_BUILD_ROOT "${_root}" CACHE PATH "Folder of all builds of this source tree (presets, pip)")
mark_as_advanced(GOTM_BUILD_ROOT)

# Use use position-independent code (-fPIC) everywhere if building shared
# libraries or the Python extension
if(BUILD_SHARED_LIBS OR GOTM_BUILD_PYTHON)
  set(CMAKE_POSITION_INDEPENDENT_CODE ON)
endif()

# Specify default build type for single-build-type systems (not VS)
if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
  set(CMAKE_BUILD_TYPE
      "Release"
      CACHE STRING "Choose the type of build." FORCE)
  set_property(CACHE CMAKE_BUILD_TYPE PROPERTY STRINGS "Debug" "Release"
                                               "MinSizeRel" "RelWithDebInfo")
endif()

# To check version of configuration file
# Version of the gotm.yaml format; independent of the GOTM version (GOTM 7 reads
# the version 7 format)
add_definitions(-D_CFG_VERSION_=7)

# ----------------------------
# User-configurable options
# ----------------------------

option(
  GOTM_USE_CVMIX
  "Include support for the CVMix turbulence closure models (github.com/CVMix)"
  OFF)

option(
  GOTM_USE_FABM
  "Include support for Framework for Aquatic Biogeochemical Models (fabm.net)"
  ON)

option(GOTM_USE_STIM
       "Include support for Simple Thermodynamic Ice Models - STIM" OFF)

option(GOTM_USE_NetCDF "Enable output in NetCDF format" ON)

if(MSVC)
  option(GOTM_EMBED_VERSION "Embed GOTM version information" OFF)
else(MSVC)
  option(GOTM_EMBED_VERSION "Embed GOTM version information" ON)
endif(MSVC)

option(GOTM_USE_SEAGRASS "Enable seagrass module" ON)


# ----------------------------
# Dependencies
# ----------------------------

if(NOT EXISTS "${CMAKE_CURRENT_LIST_DIR}/extern/gsw/CMakeLists.txt")
  message(
    FATAL_ERROR
      "TEOS-10 GSW-Fortran toolbox not found at extern/gsw. Please retrieve this submodule first by running \"git submodule update --init\" within your GOTM source directory."
  )
else()
  set(GSW_BUILD_STATIC_LIBS ON)
  add_subdirectory("${CMAKE_CURRENT_LIST_DIR}/extern/gsw" extern/gsw)
endif()

# fortran-yaml: one copy for GOTM, flexout and FABM, the standalone library that
# flexout brings in as its submodule (extern/flexout/extern/fortran-yaml). It is added
# here, before flexout and FABM, which then use it: FABM's own copy (src/yaml) is not
# built. Its version is that pinned by flexout.
set(GOTM_YAML_DIR "${CMAKE_CURRENT_LIST_DIR}/extern/flexout/extern/fortran-yaml")
if(TARGET yaml)
  message(
    FATAL_ERROR
      "A yaml target exists already: GOTM must use fortran-yaml from ${GOTM_YAML_DIR}."
  )
elseif(NOT EXISTS "${GOTM_YAML_DIR}/CMakeLists.txt")
  message(
    FATAL_ERROR
      "fortran-yaml not found at extern/flexout/extern/fortran-yaml. Please retrieve it first by running \"git submodule update --init --recursive\" within your GOTM source directory."
  )
endif()
add_subdirectory("${GOTM_YAML_DIR}" extern/yaml)
set_property(TARGET yaml PROPERTY FOLDER yaml)
find_package(Git QUIET)
if(GIT_FOUND)
  execute_process(
    COMMAND ${GIT_EXECUTABLE} log -1 --format=%h
    WORKING_DIRECTORY "${GOTM_YAML_DIR}"
    OUTPUT_VARIABLE GOTM_YAML_COMMIT
    OUTPUT_STRIP_TRAILING_WHITESPACE ERROR_QUIET)
endif()
message(STATUS "fortran-yaml: ${GOTM_YAML_DIR} ${GOTM_YAML_COMMIT}")

if(NOT EXISTS "${CMAKE_CURRENT_LIST_DIR}/extern/flexout/src/CMakeLists.txt")
  message(
    FATAL_ERROR
      "Flexible output manager not found at extern/flexout. Please retrieve this submodule first by running \"git submodule update --init --recursive\" within your GOTM source directory."
  )
else()
  set(FLEXOUT_USE_NetCDF
      ${GOTM_USE_NetCDF}
      CACHE BOOL "Enable output in NetCDF format" FORCE)
  mark_as_advanced(FLEXOUT_USE_NetCDF)
  # In a conda environment, use its NetCDF (its netcdf.mod matches its compiler),
  # not one found earlier on the system; -DNetCDF_CONFIG_EXECUTABLE=... overrides.
  if(DEFINED ENV{CONDA_PREFIX} AND NOT DEFINED NetCDF_CONFIG_EXECUTABLE
     AND EXISTS "$ENV{CONDA_PREFIX}/bin/nf-config")
    set(NetCDF_CONFIG_EXECUTABLE "$ENV{CONDA_PREFIX}/bin/nf-config"
        CACHE FILEPATH "NetCDF-Fortran configuration tool")
  endif()
  add_subdirectory("${CMAKE_CURRENT_LIST_DIR}/extern/flexout" extern/flexout)
endif()

if(GOTM_USE_CVMIX)
  if(NOT EXISTS "${CMAKE_CURRENT_LIST_DIR}/extern/CVMix-src/CMakeLists.txt")
    message(
      FATAL_ERROR
        "CVMix not found at extern/CVMix-src. Please retrieve this submodule first by running \"git submodule update --init\" within your GOTM source directory - followed by \"git pull --recurse-submodules\"."
    )
  else()
    # mark_as_advanced(FORCE CVMIX_BASE CVMIX_EMBED_VERSION)
    add_subdirectory("${CMAKE_CURRENT_LIST_DIR}/extern/CVMix-src"
                     extern/CVMix-src EXCLUDE_FROM_ALL)
  endif()
endif(GOTM_USE_CVMIX)

if(GOTM_USE_FABM)
  mark_as_advanced(FORCE FABM_PREFIX FABM_BASE FABM_EMBED_VERSION)
  if(NOT FABM_BASE AND FABM_PREFIX)
    # FABM must be pre-built: use FABM_PREFIX to locate existing include and lib
    # directories.
    find_package(fabm REQUIRED CONFIG HINTS "${FABM_PREFIX}" NO_DEFAULT_PATH)
    mark_as_advanced(CLEAR FABM_PREFIX)
  else()
    find_path(
      FABM_BASE src/fabm.F90
      HINTS ${CMAKE_CURRENT_LIST_DIR}/extern/fabm
      DOC "Path to FABM source directory."
      NO_CMAKE_FIND_ROOT_PATH)
    set(FABM_EMBED_VERSION
        ${GOTM_EMBED_VERSION}
        CACHE BOOL "Embed FABM version information" FORCE)
    set(FABM_FORCED_HOST gotm)
    add_subdirectory("${FABM_BASE}" extern/fabm)
    mark_as_advanced(CLEAR FABM_BASE)
  endif()
endif(GOTM_USE_FABM)

if(GOTM_USE_STIM)
  mark_as_advanced(FORCE STIM_BASE STIM_EMBED_VERSION)
  find_path(
    STIM_BASE src/stim_version.F90.in
    HINTS ${CMAKE_CURRENT_LIST_DIR}/extern/stim
    DOC "Path to STIM source directory."
    NO_CMAKE_FIND_ROOT_PATH)
  set(STIM_EMBED_VERSION
      ${GOTM_EMBED_VERSION}
      CACHE BOOL "Embed STIM version information" FORCE)
  add_subdirectory("${STIM_BASE}" extern/stim)
  mark_as_advanced(CLEAR STIM_BASE)
endif(GOTM_USE_STIM)

# ----------------------------
# GOTM itself
# ----------------------------

# Set default installation prefix (done after dependencies to ensure ours takes
# precedence). The installation is a self-contained tree (bin, lib, include, cmake)
# and is not put directly into a shared prefix such as ~/.local or $CONDA_PREFIX:
# GOTM, FABM, yaml and flexout install generic library and module names (libutil.a,
# libconfig.a, yaml.mod, ...) into a flat lib and include. Only the executable is
# made visible on PATH, by a link (GOTM_LINK_DIR, see src/CMakeLists.txt).
if(WIN32)
  if(DEFINED ENV{CONDA_PREFIX})
    set(DEFAULT_PREFIX "$ENV{CONDA_PREFIX}/Library/opt/gotm")
  elseif(DEFINED ENV{LOCALAPPDATA})
    set(DEFAULT_PREFIX "$ENV{LOCALAPPDATA}/Programs/gotm")
  else()
    set(DEFAULT_PREFIX "$ENV{APPDATA}/gotm")
  endif()
else()
  if(DEFINED ENV{CONDA_PREFIX})
    set(DEFAULT_PREFIX "$ENV{CONDA_PREFIX}/opt/gotm")
  else()
    set(DEFAULT_PREFIX "$ENV{HOME}/.local/opt/gotm")
  endif()
endif()
if(CMAKE_INSTALL_PREFIX_INITIALIZED_TO_DEFAULT)
  # Still on CMake default - override with our own default.
  set(CMAKE_INSTALL_PREFIX
      ${DEFAULT_PREFIX}
      CACHE PATH "Directory to install GOTM in" FORCE)
else()
  # Just set the doc string for the variable.
  set(CMAKE_INSTALL_PREFIX
      ${DEFAULT_PREFIX}
      CACHE PATH "Directory to install GOTM in")
endif()

include("${CMAKE_CURRENT_LIST_DIR}/src/CMakeLists.txt")
if(GOTM_BUILD_PYTHON)
  if(GOTM_BUILD_LIBRARIES_ONLY)
    message(FATAL_ERROR "GOTM_BUILD_PYTHON requires the full model; switch off GOTM_BUILD_LIBRARIES_ONLY.")
  endif()
  add_subdirectory("${CMAKE_CURRENT_LIST_DIR}/python" python)
endif()
if(CMAKE_PROJECT_NAME STREQUAL PROJECT_NAME)
  enable_testing()
endif()
add_subdirectory("${CMAKE_CURRENT_LIST_DIR}/tests" tests)
if(NOT GOTM_BUILD_PYTHON AND NOT GOTM_BUILD_LIBRARIES_ONLY AND CMAKE_PROJECT_NAME STREQUAL PROJECT_NAME)
  include("${CMAKE_CURRENT_LIST_DIR}/cmake/pip_install.cmake")
endif()

include(FeatureSummary)
if(CMAKE_PROJECT_NAME STREQUAL PROJECT_NAME)
  # feature_summary(WHAT ENABLED_FEATURES DISABLED_FEATURES PACKAGES_FOUND)
  feature_summary(FILENAME ${CMAKE_CURRENT_BINARY_DIR}/features.log WHAT ALL)
endif()
