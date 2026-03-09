include("jmfwg06/CMakeLists.txt")

add_library(teos10
   density.F90
   gsw_nsquared_noneq.f90
)
target_link_libraries(teos10 PRIVATE yaml jmfwg06 gsw_static)
target_include_directories(util PUBLIC $<BUILD_INTERFACE:$<TARGET_PROPERTY:util,Fortran_MODULE_DIRECTORY>> $<INSTALL_INTERFACE:include>)
set_property(TARGET util PROPERTY FOLDER gotm)

install(TARGETS teos10 jmfwg06
   EXPORT gotmConfig
   LIBRARY DESTINATION lib 
   ARCHIVE DESTINATION lib
)
