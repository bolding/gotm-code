find_package(Git QUIET)
if(GIT_FOUND)
  execute_process(COMMAND ${GIT_EXECUTABLE} describe --always --dirty
                  OUTPUT_VARIABLE GIT_COMMIT_ID
                  OUTPUT_STRIP_TRAILING_WHITESPACE
                  ERROR_QUIET
                 )
  execute_process(COMMAND ${GIT_EXECUTABLE} name-rev --name-only HEAD
                  OUTPUT_VARIABLE GIT_BRANCH_NAME
                  OUTPUT_STRIP_TRAILING_WHITESPACE
                  ERROR_QUIET
                 )
endif()
# Not a git checkout (e.g. a source distribution) or no git: the release version
if(NOT GIT_COMMIT_ID AND DEFINED FALLBACK_VERSION)
  set(GIT_COMMIT_ID "${FALLBACK_VERSION}")
  set(GIT_BRANCH_NAME "unknown")
endif()
message(STATUS "On branch ${GIT_BRANCH_NAME} with commit id ${GIT_COMMIT_ID}")
configure_file("${INFILE}" "${OUTFILE}")
