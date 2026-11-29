# cython: language_level=3
"""Low-level bindings to the GOTM Fortran driver (module ``gotm_capi``).

Use :class:`gotm.Simulation` instead of calling these directly.
"""

cimport numpy as cnp
import numpy as np

cnp.import_array()

cdef enum:
    NSTR = 256

cdef extern void gotm_c_configure(const char* yaml, int nyaml, const char* oid, int noid,
                                  const char* wyaml, int nwyaml, int detail,
                                  const char* wschema, int nwschema,
                                  int list_variables, int ignore_unknown)
cdef extern void gotm_c_initialize()
cdef extern void gotm_c_time_range(long long* first, long long* last)
cdef extern void gotm_c_get_time(int* julianday, int* secondsofday, double* fsecondsofday)
cdef extern void gotm_c_start()
cdef extern void gotm_c_step_prepare(long long n)
cdef extern void gotm_c_step_surface()
cdef extern void gotm_c_step_meanflow()
cdef extern void gotm_c_step_biogeochemistry(long long n)
cdef extern void gotm_c_step_turbulence()
cdef extern void gotm_c_step_diagnostics()
cdef extern void gotm_c_step_output(long long n)
cdef extern void gotm_c_finalize()
cdef extern int gotm_c_field_count()
cdef extern void gotm_c_field_info(int i, char* name, char* units, char* long_name, int nstr,
                                   int* ndim, int* length, double** ptr)
cdef extern void gotm_c_version(char* commit, char* branch, int nstr)
cdef extern int gotm_c_features()


def configure(str yaml_file="gotm.yaml", str output_id="", str write_yaml="", int detail=1,
              str write_schema="", bint list_variables=False, bint ignore_unknown_config=False):
    cdef bytes y = yaml_file.encode(), o = output_id.encode()
    cdef bytes w = write_yaml.encode(), s = write_schema.encode()
    gotm_c_configure(y, len(y), o, len(o), w, len(w), detail, s, len(s),
                     list_variables, ignore_unknown_config)


def initialize():
    gotm_c_initialize()


def time_range():
    cdef long long first, last
    gotm_c_time_range(&first, &last)
    return first, last


def get_time():
    cdef int jul, secs
    cdef double fsecs
    gotm_c_get_time(&jul, &secs, &fsecs)
    return jul, secs, fsecs


def start():
    gotm_c_start()


def step_prepare(long long n):
    gotm_c_step_prepare(n)


def step_surface():
    gotm_c_step_surface()


def step_meanflow():
    gotm_c_step_meanflow()


def step_biogeochemistry(long long n):
    gotm_c_step_biogeochemistry(n)


def step_turbulence():
    gotm_c_step_turbulence()


def step_diagnostics():
    gotm_c_step_diagnostics()


def step_output(long long n):
    gotm_c_step_output(n)


def finalize():
    gotm_c_finalize()


def fields():
    """Return a list of (name, units, long_name, array) for all registered variables.

    Each array is a view of GOTM's own memory: it changes as the model runs,
    and writing to it changes the model state. Scalars are arrays of length 1.
    """
    cdef char name[NSTR]
    cdef char units[NSTR]
    cdef char long_name[NSTR]
    cdef int ndim, length
    cdef double* ptr
    result = []
    for i in range(1, gotm_c_field_count() + 1):
        gotm_c_field_info(i, name, units, long_name, NSTR, &ndim, &length, &ptr)
        arr = np.asarray(<double[:length]> ptr)
        result.append((name.decode(), units.decode(), long_name.decode(), ndim, arr))
    return result


def version():
    cdef char commit[NSTR]
    cdef char branch[NSTR]
    gotm_c_version(commit, branch, NSTR)
    return commit.decode(), branch.decode()


def features():
    cdef int flags = gotm_c_features()
    return {
        "fabm": bool(flags & 1),
        "cvmix": bool(flags & 2),
        "stim": bool(flags & 4),
        "seagrass": bool(flags & 8),
    }
