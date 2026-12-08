# The Python front end: the C interface to the GOTM driver (gotm_capi), the
# Cython extension _gotm and the pure-Python package. Built when
# GOTM_BUILD_PYTHON is ON, normally through scikit-build-core (pip install .).

enable_language(C)
find_package(Python REQUIRED COMPONENTS Interpreter Development.Module NumPy)

# Cython is run as a program, so it must be importable by the interpreter found above.
execute_process(
  COMMAND "${Python_EXECUTABLE}" -c "import Cython; print(Cython.__version__)"
  OUTPUT_VARIABLE CYTHON_VERSION OUTPUT_STRIP_TRAILING_WHITESPACE
  RESULT_VARIABLE CYTHON_FOUND)
if(NOT CYTHON_FOUND EQUAL 0)
  message(FATAL_ERROR "Cython not found for ${Python_EXECUTABLE}")
endif()
message(STATUS "Found Cython ${CYTHON_VERSION}")

add_library(gotm_capi STATIC gotm_capi.F90 gotm_capi_turbulence.F90)
target_link_libraries(gotm_capi PUBLIC gotm)
if(GOTM_USE_FABM)
  target_link_libraries(gotm_capi PUBLIC fabm)
endif()
set_property(TARGET gotm_capi PROPERTY FOLDER python)

set(PYX ${CMAKE_CURRENT_SOURCE_DIR}/gotm/_gotm.pyx)
set(C_OUT ${CMAKE_CURRENT_BINARY_DIR}/_gotm.c)
add_custom_command(
  OUTPUT ${C_OUT}
  COMMAND "${Python_EXECUTABLE}" -m cython -3 ${PYX} -o ${C_OUT}
  DEPENDS ${PYX}
  COMMENT "Cythonizing _gotm.pyx"
  VERBATIM)

python_add_library(_gotm MODULE WITH_SOABI ${C_OUT})
target_link_libraries(_gotm PRIVATE gotm_capi Python::NumPy)
target_compile_definitions(_gotm PRIVATE NPY_NO_DEPRECATED_API=NPY_1_7_API_VERSION)
# Link with the Fortran compiler so the Fortran runtime is included.
set_target_properties(_gotm PROPERTIES LINKER_LANGUAGE Fortran)
set_property(TARGET _gotm PROPERTY FOLDER python)

configure_file(gotm/_version.py.in ${CMAKE_CURRENT_BINARY_DIR}/_version.py @ONLY)

install(TARGETS _gotm DESTINATION gotm COMPONENT python)
install(FILES ${CMAKE_CURRENT_BINARY_DIR}/_version.py DESTINATION gotm COMPONENT python)

# pip install: the gotm executable as well, into the environment's bin directory
# (Scripts on Windows), so that one pip install gives both roads.
option(GOTM_PYTHON_INSTALL_EXECUTABLE "pip install: install the gotm executable too" ON)
if(SKBUILD AND GOTM_PYTHON_INSTALL_EXECUTABLE)
  install(TARGETS gotm_exe RUNTIME DESTINATION "${SKBUILD_SCRIPTS_DIR}" COMPONENT python)
endif()
