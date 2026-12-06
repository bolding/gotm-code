add_library(gotm_fabm
   gotm_fabm.F90
)
target_link_libraries(gotm_fabm PUBLIC gotm_kinds fabm field_manager PRIVATE util yaml)
target_include_directories(gotm_fabm PUBLIC $<BUILD_INTERFACE:$<TARGET_PROPERTY:gotm_fabm,Fortran_MODULE_DIRECTORY>> $<INSTALL_INTERFACE:include>)
add_library(gotm::gotm_fabm ALIAS gotm_fabm)
set_property(TARGET gotm_fabm PROPERTY FOLDER gotm)
if(FABM_USE_CONTIGUOUS)
   target_compile_definitions(gotm_fabm PRIVATE _CONTIGUOUS_=,contiguous)
else()
   target_compile_definitions(gotm_fabm PRIVATE _CONTIGUOUS_=)
endif()

if(NOT GOTM_BUILD_LIBRARIES_ONLY)
   # FABM input handling needs the input manager, which is not part of a
   # libraries-only build.
   add_library(gotm_fabm_io
               gotm_fabm_input.F90
   )
   target_link_libraries(gotm_fabm_io PUBLIC gotm_kinds PRIVATE input_manager gotm_fabm fabm config)
   set_property(TARGET gotm_fabm_io PROPERTY FOLDER gotm)
endif()

install(TARGETS gotm_fabm 
   EXPORT gotmConfig
   LIBRARY DESTINATION lib 
   ARCHIVE DESTINATION lib
)
install(FILES 
   $<TARGET_PROPERTY:gotm_fabm,Fortran_MODULE_DIRECTORY>/\${BUILD_TYPE}/gotm_fabm.mod
   DESTINATION include
)
