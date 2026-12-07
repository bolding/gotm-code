add_library(observations
   analytical_profile.F90
   const_nns.F90
   const_nnt.F90
   observations.F90
)
target_link_libraries(observations PUBLIC gotm_kinds PRIVATE gsw_static util input_manager config)
set_property(TARGET observations PROPERTY FOLDER gotm)
