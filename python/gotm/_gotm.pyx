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
                                  int list_variables, int ignore_unknown,
                                  int ext_input, int ext_output)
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
cdef extern void gotm_c_finalize_library()
cdef extern void gotm_c_column_check(char* message, int nstr)
cdef extern int gotm_c_column_begin()
cdef extern int gotm_c_column_capture()
cdef extern void gotm_c_column_select(int icol)
cdef extern void gotm_c_columns_free()
cdef extern void gotm_c_fluxes_for_sst(double sst, double* fluxes)
cdef extern int gotm_c_field_count()
cdef extern void gotm_c_field_info(int i, char* name, char* units, char* long_name, int nstr,
                                   int* ndim, int* length, double** ptr)
cdef extern void gotm_c_version(char* commit, char* branch, int nstr)
cdef extern void gotm_c_build_type(char* build, int nstr)
cdef extern int gotm_c_features()
cdef extern void gotm_c_field_meta(int i, char* standard_name, char* category, char* dimension, int nstr,
                                   int* output_level)
cdef extern int gotm_c_input_count()
cdef extern void gotm_c_input_info(int i, char* name, char* path, int nstr, int* kind, int* method, int* index,
                                   double* scale_factor, double* add_offset, double* minimum, double* maximum,
                                   double** ptr, int* length)
ctypedef void (*input_callback_t)(int, int, int, double*) noexcept
cdef extern void gotm_c_set_input_callback(input_callback_t f)


def configure(str yaml_file="gotm.yaml", str output_id="", str write_yaml="", int detail=1,
              str write_schema="", bint list_variables=False, bint ignore_unknown_config=False,
              bint external_input=False, bint external_output=False):
    cdef bytes y = yaml_file.encode(), o = output_id.encode()
    cdef bytes w = write_yaml.encode(), s = write_schema.encode()
    gotm_c_configure(y, len(y), o, len(o), w, len(w), detail, s, len(s),
                     list_variables, ignore_unknown_config, external_input, external_output)


def initialize():
    gotm_c_initialize()
    _raise_callback_error()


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
    _raise_callback_error()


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


_finalize_library_registered = False


def finalize():
    global _finalize_library_registered
    gotm_c_finalize()
    if not _finalize_library_registered:
        import atexit
        atexit.register(gotm_c_finalize_library)
        _finalize_library_registered = True


def column_check():
    """After initialize(): why this configuration cannot be one of several columns ("" if it can)."""
    cdef char message[NSTR]
    gotm_c_column_check(message, NSTR)
    return message.decode()


def column_begin():
    """Before initialize(): create a new column and make it current (returns its 0-based index)."""
    return gotm_c_column_begin() - 1


def column_capture():
    """After initialize(): take over the state as a new column (returns its 0-based index)
    and prepare for initializing the next one. Field views taken before stay valid."""
    return gotm_c_column_capture() - 1


def column_select(int icol):
    """Make column ``icol`` (0-based) current."""
    gotm_c_column_select(icol + 1)


def columns_free():
    """Release all columns."""
    gotm_c_columns_free()


def fluxes_for_sst(double sst):
    """The bulk fluxes for sea surface temperature ``sst`` (degC) and the current inputs,
    without changing the model state. Call after step_prepare (before step_surface).
    Returns a dict: sensible, latent, longwave (W/m2, positive into the ocean),
    taux, tauy (Pa), evaporation (m/s)."""
    cdef double f[6]
    gotm_c_fluxes_for_sst(sst, f)
    return dict(sensible=f[0], latent=f[1], longwave=f[2], taux=f[3], tauy=f[4], evaporation=f[5])


def fields():
    """Return a list of (name, units, long_name, ndim, array) for all registered variables.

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


def build_type():
    cdef char build[NSTR]
    gotm_c_build_type(build, NSTR)
    return build.decode()


def features():
    cdef int flags = gotm_c_features()
    return {
        "fabm": bool(flags & 1),
        "cvmix": bool(flags & 2),
        "stim": bool(flags & 4),
        "seagrass": bool(flags & 8),
    }


def field_meta():
    """Per registered field (same order as fields()): standard_name, category, dimension, output_level."""
    cdef char standard_name[NSTR]
    cdef char category[NSTR]
    cdef char dimension[NSTR]
    cdef int level
    result = []
    for i in range(1, gotm_c_field_count() + 1):
        gotm_c_field_meta(i, standard_name, category, dimension, NSTR, &level)
        result.append((standard_name.decode(), category.decode(), dimension.decode(), level))
    return result


def input_count():
    """Number of registered inputs."""
    return gotm_c_input_count()


def inputs():
    """All registered inputs: dicts with name, path, kind ("scalar"/"profile"), method,
    index, scale_factor, add_offset, minimum, maximum and target (a view of the value or
    profile data in GOTM's memory)."""
    cdef char name[NSTR]
    cdef char path[NSTR]
    cdef int kind, method, index, length
    cdef double scale_factor, add_offset, minimum, maximum
    cdef double* ptr
    result = []
    for i in range(1, gotm_c_input_count() + 1):
        gotm_c_input_info(i, name, path, NSTR, &kind, &method, &index, &scale_factor, &add_offset,
                          &minimum, &maximum, &ptr, &length)
        result.append(dict(name=name.decode(), path=path.decode(), kind="scalar" if kind == 0 else "profile",
                           method=method, index=index, scale_factor=scale_factor, add_offset=add_offset,
                           minimum=minimum, maximum=maximum, target=np.asarray(<double[:length]> ptr)))
    return result


# The Python function that provides external inputs, and an exception it raised
# (raised again once control is back in Python).
_input_function = None
_callback_error = None


cdef void _input_callback(int jul, int secs, int nlev, double* z) noexcept with gil:
    global _callback_error
    if _callback_error is not None or _input_function is None:
        return
    try:
        zz = None if nlev < 0 else np.asarray(<double[:nlev + 1]> z).copy()
        _input_function(jul, secs, zz)
    except BaseException as e:
        _callback_error = e


def _raise_callback_error():
    global _callback_error
    if _callback_error is not None:
        e, _callback_error = _callback_error, None
        raise e


def set_input_function(f):
    """Register f(julianday, secondsofday, z) to provide the inputs that GOTM leaves to
    the external driver (configure(..., external_input=True)); None removes it."""
    global _input_function
    _input_function = f
    if f is None:
        gotm_c_set_input_callback(NULL)
    else:
        gotm_c_set_input_callback(<input_callback_t> _input_callback)


# ---------------------------------------------------------------------------
# Turbulence closure for many columns (gotm_capi_turbulence.F90)

cdef extern void gotm_c_turbulence_initialize(int nlev, int ncols, const char* yaml, int nyaml)
cdef extern void gotm_c_turbulence_array(char name, double** ptr)
cdef extern void gotm_c_turbulence_step(int ncols, int nlev, double dt, const int* mask, const double* h,
                                        const double* D, const double* u_taus, const double* u_taub,
                                        const double* z0s, const double* z0b, const double* NN,
                                        const double* SS, const double* xP, int has_xp)
cdef extern void gotm_c_turbulence_finalize()


def turbulence_initialize(int nlev, int ncols, str yaml_file=""):
    cdef bytes y = yaml_file.encode()
    gotm_c_turbulence_initialize(nlev, ncols, y, len(y))


def turbulence_array(str name, int nlev, int ncols):
    """View (ncols, nlev+1) of the shared array: tke, eps, L, num or nuh."""
    cdef double* ptr
    code = TURBULENCE_CODES[name]
    gotm_c_turbulence_array(code[0], &ptr)
    if ptr == NULL:
        return None
    return np.asarray(<double[:ncols, :nlev + 1]> ptr)


def turbulence_step(double dt, const int[::1] mask not None, const double[:, ::1] h not None,
                    const double[::1] D not None, const double[::1] u_taus not None,
                    const double[::1] u_taub not None, const double[::1] z0s not None,
                    const double[::1] z0b not None, const double[:, ::1] NN not None,
                    const double[:, ::1] SS not None, const double[:, ::1] xP=None):
    cdef int ncols = h.shape[0], nlev = h.shape[1] - 1
    cdef const double* pxp = &NN[0, 0]
    cdef int has_xp = 0
    if xP is not None:
        pxp = &xP[0, 0]
        has_xp = 1
    gotm_c_turbulence_step(ncols, nlev, dt, &mask[0], &h[0, 0], &D[0], &u_taus[0], &u_taub[0], &z0s[0],
                           &z0b[0], &NN[0, 0], &SS[0, 0], pxp, has_xp)


def turbulence_finalize():
    gotm_c_turbulence_finalize()


cdef extern void gotm_c_turbulence_initialize_3d(int nlev, int nx, int ny, const int* mask, const int* kbot,
                                               const char* yaml, int nyaml)
cdef extern int gotm_c_turbulence_state_flags()
cdef extern void gotm_c_turbulence_poison(int on)
cdef extern void gotm_c_turbulence_initial_profile(char name, double* profile)
cdef extern void gotm_c_turbulence_step_3d(int nx, int ny, int nlev, double dt, const double* h, const double* D,
                                           const double* u_taus, const double* u_taub, const double* z0s,
                                           const double* z0b, const double* NN, const double* SS,
                                           const double* xP, int has_xp, double* tke, double* eps, double* L,
                                           double* num, double* nuh, double* kb, double* epsb)

TURBULENCE_CODES = {"tke": b"t", "eps": b"e", "L": b"l", "num": b"m", "nuh": b"h", "kb": b"k", "epsb": b"b"}


def turbulence_initialize_3d(int nlev, const int[:, ::1] mask not None, const int[:, ::1] kbot not None,
                             str yaml_file=""):
    cdef bytes y = yaml_file.encode()
    if kbot.shape[0] != mask.shape[0] or kbot.shape[1] != mask.shape[1]:
        raise ValueError("kbot must have the shape of mask")
    gotm_c_turbulence_initialize_3d(nlev, mask.shape[1], mask.shape[0], &mask[0, 0], &kbot[0, 0], y, len(y))


def turbulence_state_names():
    """Names of the arrays that carry information from one step to the next."""
    cdef int flags = gotm_c_turbulence_state_flags()
    names = ["tke", "eps", "L", "num", "nuh"]
    for bit, name in ((1, "kb"), (2, "epsb")):
        if flags & bit:
            names.append(name)
    return tuple(names)


def turbulence_poison(bint on):
    gotm_c_turbulence_poison(on)


def turbulence_initial_profile(str name, int nlev):
    """Profile (nlev+1) of a state array after initialisation."""
    code = TURBULENCE_CODES[name]
    cdef double[::1] out = np.empty(nlev + 1)
    gotm_c_turbulence_initial_profile(code[0], &out[0])
    return np.asarray(out)


def turbulence_step_3d(double dt, const double[:, :, ::1] h not None, const double[:, ::1] D not None,
                       const double[:, ::1] u_taus not None, const double[:, ::1] u_taub not None,
                       const double[:, ::1] z0s not None, const double[:, ::1] z0b not None,
                       const double[:, :, ::1] NN not None, const double[:, :, ::1] SS not None,
                       double[:, :, ::1] tke not None, double[:, :, ::1] eps not None,
                       double[:, :, ::1] L not None, double[:, :, ::1] num not None,
                       double[:, :, ::1] nuh not None, double[:, :, ::1] kb=None, double[:, :, ::1] epsb=None,
                       const double[:, :, ::1] xP=None):
    cdef int nlev = h.shape[0], ny = h.shape[1], nx = h.shape[2]
    cdef const double* pxp = &NN[0, 0, 0]
    cdef int has_xp = 0
    cdef double dummy = 0.0
    cdef double* pkb = &dummy
    cdef double* pepsb = &dummy
    if xP is not None:
        pxp = &xP[0, 0, 0]
        has_xp = 1
    if kb is not None:
        pkb = &kb[0, 0, 0]
    if epsb is not None:
        pepsb = &epsb[0, 0, 0]
    gotm_c_turbulence_step_3d(nx, ny, nlev, dt, &h[0, 0, 0], &D[0, 0], &u_taus[0, 0], &u_taub[0, 0], &z0s[0, 0],
                              &z0b[0, 0], &NN[0, 0, 0], &SS[0, 0, 0], pxp, has_xp, &tke[0, 0, 0], &eps[0, 0, 0],
                              &L[0, 0, 0], &num[0, 0, 0], &nuh[0, 0, 0], pkb, pepsb)


# ---------------------------------------------------------------------------
# Fortran output to a Python logger
#
# GOTM writes to the standard output and error of the process (file descriptors 1
# and 2). While capturing, both point to a temporary file, which is read afterwards.
# If Fortran stops the process during a capture, a C exit handler copies what was
# captured to the original standard error, so the message is not lost.

cdef extern from "unistd.h" nogil:
    int dup(int fd)
    int dup2(int fd, int fd2)
    ssize_t read(int fd, void* buf, size_t n)
    ssize_t write(int fd, const void* buf, size_t n)
    long lseek(int fd, long offset, int whence)
    int ftruncate(int fd, long length)
cdef extern from "stdlib.h" nogil:
    int atexit(void (*f)() noexcept nogil)
cdef extern void gotm_c_flush_output()

cdef int _saved_out = -1, _saved_err = -1, _capture_fd = -1
cdef bint _exit_handler = False


cdef void _replay_capture() noexcept nogil:
    cdef char buf[4096]
    cdef ssize_t n
    if _capture_fd < 0:
        return
    dup2(_saved_out, 1)
    dup2(_saved_err, 2)
    lseek(_capture_fd, 0, 0)
    n = read(_capture_fd, buf, 4096)
    while n > 0:
        write(_saved_err, buf, n)
        n = read(_capture_fd, buf, 4096)


def capture_begin(int fd):
    """Point standard output and error to the open file ``fd`` (emptied first)."""
    global _saved_out, _saved_err, _capture_fd, _exit_handler
    if _capture_fd >= 0:
        raise RuntimeError("Fortran output is already being captured")
    gotm_c_flush_output()
    if _saved_out < 0:
        _saved_out = dup(1)
        _saved_err = dup(2)
    if not _exit_handler:
        atexit(_replay_capture)
        _exit_handler = True
    ftruncate(fd, 0)
    lseek(fd, 0, 0)
    dup2(fd, 1)
    dup2(fd, 2)
    _capture_fd = fd


def capture_end():
    """Restore standard output and error."""
    global _capture_fd
    if _capture_fd < 0:
        return
    gotm_c_flush_output()
    dup2(_saved_out, 1)
    dup2(_saved_err, 2)
    _capture_fd = -1
