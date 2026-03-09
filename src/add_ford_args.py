#!/usr/bin/env python3
"""
Add FORD !! documentation to undocumented intent() argument declarations
in GOTM Fortran source files.

For declarations that already have trailing !! comments, they are left unchanged.
For those without, a description is generated from a domain-specific dictionary
or from patterns in the variable name, intent, and type.
"""

import re
import sys
from pathlib import Path

# ---------------------------------------------------------------------------
# Domain-specific variable dictionary  (lowercase keys)
# ---------------------------------------------------------------------------
VAR_DICT = {
    # Dimensions / grid
    'nlev':        'Number of vertical layers',
    'n':           'Number of elements',
    'cols':        'Number of columns',
    'ncols':       'Number of columns',
    'nrows':       'Number of rows',
    'i':           'Layer index',
    'j':           'Index',
    'k':           'Index',
    'l':           'Index',
    'il':          'Index',

    # Time
    'dt':          'Time step (s)',
    'time':        'Model time (s)',
    'jul':         'Julian day number',
    'julday':      'Julian day number',
    'julian':      'Julian day number',
    'secs':        'Seconds of the day',
    'jul1':        'Julian day number (start)',
    'secs1':       'Seconds of day (start)',
    'jul2':        'Julian day number (end)',
    'secs2':       'Seconds of day (end)',
    'j1':          'Julian day (start)',
    's1':          'Seconds (start)',
    'j2':          'Julian day (end)',
    's2':          'Seconds (end)',
    'j':           'Julian day',
    's':           'Seconds',
    'yday':        'Year day (1–365/366)',
    'iday':        'Day index',
    'yyyy':        'Year (4-digit)',
    'mm':          'Month (1–12)',
    'dd':          'Day of month (1–31)',
    'hh':          'Hour (0–23)',
    'min':         'Minute (0–59)',
    'sec':         'Second (0–59)',

    # Velocity
    'u':           'x-component of velocity (m/s)',
    'v':           'y-component of velocity (m/s)',
    'w':           'Vertical velocity (m/s)',
    'u10':         'x-component of wind speed at 10 m height (m/s)',
    'v10':         'y-component of wind speed at 10 m height (m/s)',
    'tx':          'x-component of surface wind stress divided by rho_0 (m^2/s^2)',
    'ty':          'y-component of surface wind stress divided by rho_0 (m^2/s^2)',
    'taux':        'x-component of surface wind stress (N/m^2)',
    'tauy':        'y-component of surface wind stress (N/m^2)',
    'u_taus':      'Surface friction velocity (m/s)',
    'u_taub':      'Bottom friction velocity (m/s)',
    'uobs':        'Observed x-velocity profile (m/s)',
    'vobs':        'Observed y-velocity profile (m/s)',

    # Turbulence
    'tke':         'Turbulent kinetic energy (m^2/s^2)',
    'eps':         'Rate of TKE dissipation (m^2/s^3)',
    'num':         'Turbulent diffusivity of momentum (m^2/s)',
    'nuh':         'Turbulent diffusivity of heat (m^2/s)',
    'nus':         'Turbulent diffusivity of salinity (m^2/s)',
    'nucl':        'Turbulent eddy coefficient for Stokes-gradient momentum flux (m^2/s)',
    'sig_k':       'Schmidt number for TKE',
    'sig_e':       'Schmidt number for dissipation',
    'sig_psi':     'Schmidt number for the generic length-scale variable',
    'cmue1':       'First stability function (dimensionless)',
    'cmue2':       'Second stability function (dimensionless)',
    'cmue3':       'Third stability function (dimensionless)',
    'as':          'Dimensionless shear number alpha_M',
    'an':          'Dimensionless buoyancy number alpha_N',
    'at':          'Dimensionless buoyancy variance number alpha_B',
    'av':          'Dimensionless Stokes-Eulerian cross-shear alpha_V',
    'aw':          'Dimensionless Stokes shear alpha_W',
    'gamu':        'Non-local flux of x-momentum (m^2/s^2)',
    'gamv':        'Non-local flux of y-momentum (m^2/s^2)',
    'gamb':        'Non-local buoyancy flux',
    'gamh':        'Non-local heat flux',
    'gams':        'Non-local salinity flux',
    'p':           'Shear production of TKE (m^2/s^3)',
    'b':           'Buoyancy production of TKE (m^2/s^3)',
    'pb':          'Production of buoyancy variance (m^2/s^3)',
    'px':          'Extra production of TKE (m^2/s^3)',
    'pstk':        'Stokes shear production of TKE (m^2/s^3)',
    'rig':         'Gradient Richardson number (dimensionless)',
    'psi':         'Generic length-scale variable',
    'omega':       'Specific rate of dissipation (1/s)',
    'l':           'Turbulent length scale (m)',
    'q2over2':     'Half the turbulent velocity variance q^2/2 (m^2/s^2)',

    # Stratification / buoyancy
    'nn':          'Buoyancy frequency squared (1/s^2)',
    'ss':          'Shear frequency squared (1/s^2)',
    'nnt':         'Temperature contribution to buoyancy frequency squared (1/s^2)',
    'nns':         'Salinity contribution to buoyancy frequency squared (1/s^2)',
    'sscstk':      'Stokes-Eulerian cross-shear squared (1/s^2)',
    'ssstk':       'Stokes shear squared (1/s^2)',
    'ssu':         'x-velocity contribution to shear frequency squared (1/s^2)',
    'ssv':         'y-velocity contribution to shear frequency squared (1/s^2)',
    'buoy':        'Buoyancy (m/s^2)',

    # Temperature / salinity / density
    't':           'Conservative temperature (°C)',
    's':           'Absolute salinity (g/kg)',
    'tp':          'Potential temperature (°C)',
    'sp':          'Practical salinity (PSU)',
    'ti':          'In-situ temperature (°C)',
    'rho':         'Water density (kg/m^3)',
    'rho0':        'Reference water density (kg/m^3)',
    'sst':         'Sea surface temperature (°C)',
    'airt':        'Air temperature (°C)',
    'tobs':        'Observed temperature profile',
    'sobs':        'Observed salinity profile',

    # Grid / geometry
    'h':           'Layer thickness (m)',
    'z':           'Height of layer centres above bottom (m)',
    'zi':          'Height of layer interfaces above bottom (m)',
    'ga':          'Generalized coordinate',
    'zeta':        'Sea surface elevation (m)',
    'z0s':         'Surface roughness length (m)',
    'z0b':         'Bottom roughness length (m)',
    'pos_bc':      'Position for boundary condition (m)',

    # Air-sea / radiation
    'i_0':         'Downwelling short-wave radiation at surface (W/m^2)',
    'qe':          'Latent heat flux (W/m^2)',
    'qh':          'Sensible heat flux (W/m^2)',
    'cloud':       'Cloud cover fraction (0–1)',
    'precip':      'Precipitation rate (m/s)',
    'evap':        'Evaporation rate (m/s)',
    'albedo':      'Surface albedo (0–1)',
    'zen':         'Solar zenith angle (degrees)',
    'zenith_angle':'Solar zenith angle (degrees)',
    'rad':         'Penetrating short-wave radiation profile (W/m^2)',
    'heat':        'Total surface heat flux (W/m^2)',
    'method':      'Method selector (integer code)',
    'hum_method':  'Humidity calculation method selector',
    'airp':        'Atmospheric pressure (Pa)',
    'ta':          'Air temperature (°C or K)',
    'ta_k':        'Air temperature (K)',
    'tw':          'Water (sea surface) temperature (°C)',
    'tw_k':        'Water (sea surface) temperature (K)',
    'rhoa':        'Air density (kg/m^3)',
    'rainfall':    'Rainfall rate (m/s)',
    'cd_rain':     'Drag coefficient for rainfall momentum transfer',
    'w':           'Wind speed magnitude (m/s)',

    # Forcing / observations
    'uprof':       'Observed velocity profile (m/s)',
    'tprof':       'Observed temperature profile',
    'sprof':       'Observed salinity profile',
    'const_num':   'Constant eddy viscosity for momentum (m^2/s)',
    'const_nuh':   'Constant eddy diffusivity for heat (m^2/s)',
    'cnpar':       'Numerical "implicitness" parameter (0 = explicit, 1 = implicit)',
    'ext_method':  'External pressure gradient method selector',

    # Boundary conditions
    'bc':          'Boundary condition type',
    'type':        'Type selector',
    'ubc_type':    'Upper boundary condition type',
    'lbc_type':    'Lower boundary condition type',
    'k_ubc':       'TKE upper boundary condition',
    'k_lbc':       'TKE lower boundary condition',
    'difftopflux': 'Diffusive flux at top boundary',
    'diffbotflux': 'Diffusive flux at bottom boundary',
    'topflux':     'Value/flux at top boundary',
    'botflux':     'Value/flux at bottom boundary',
    'difftop':     'Diffusivity at top interface',
    'diffbot':     'Diffusivity at bottom interface',
    'f':           'Field array to be diffused/advected',
    'avh':         'Diffusivity profile (m^2/s)',
    'lsour':       'Linear source term coefficient',
    'qsour':       'Explicit source term',
    'posconc':     'Flag for positive-definite concentration',
    'adv_mode':    'Advection mode flag',
    'w_adv':       'Advective vertical velocity (m/s)',
    'discr':       'Advection discretisation scheme',
    'fi':          'Number of first interior layer',
    'lt':          'Number of last interior layer',

    # ODE / solver
    'ode_method':  'ODE solver method',
    'numc':        'Number of components',
    'f':           'Function value array',
    'fco':         'Function value array (previous time level)',
    'dfdt':        'Time derivative of f',

    # File / I/O
    'namlst':      'Fortran unit number for namelist file',
    'fn':          'File name',
    'fname':       'File name',
    'var_name':    'Variable name string',
    'long_name':   'Long descriptive name of the variable',
    'units':       'Physical units string',
    'name':        'Name string',
    'prefix':      'Name prefix string',
    'path':        'File system path',
    'description': 'Descriptive text',
    'location':    'Source code location identifier',
    'message':     'Status or error message',
    'error':       'Error description',
    'exe':         'Executable name',
    'ierr':        'Error code (0 = success)',
    'iflag':       'Integer flag',
    'n':           'Size or count',
    'n_fi':        'First interior layer index',
    'n_lt':        'Last interior layer index',
    'namlst':      'Namelist file unit number',
    'cfg':         'Configuration settings object',
    'branch':      'Settings branch object',
    'node':        'Settings node object',

    # FABM
    'fabm_calc':   'Flag: compute FABM biogeochemistry',

    # Coriolis
    'cor':         'Coriolis parameter (1/s)',
    'u_obs':       'Observed u-velocity for nudging (m/s)',
    'v_obs':       'Observed v-velocity for nudging (m/s)',
    'gravity':     'Gravitational acceleration (m/s^2)',
    'avmolu':      'Molecular viscosity of water (m^2/s)',
    'drag':        'Bottom drag coefficient array',
    'fric':        'Extra friction term (1/s)',
    'xp':          'Extra production of TKE (m^2/s^3)',

    # Output / diagnostics
    'jul':         'Julian day',
    'secs':        'Seconds of day',
}

# ---------------------------------------------------------------------------
# Intent → generic fallback description
# ---------------------------------------------------------------------------
INTENT_FALLBACK = {
    'in':     'Input argument',
    'out':    'Output argument',
    'inout':  'Input/output argument',
}


def get_intent(line):
    """Extract intent string from a Fortran declaration line."""
    m = re.search(r'intent\s*\(\s*(in\s*out|inout|in|out)\s*\)', line, re.IGNORECASE)
    if m:
        return m.group(1).replace(' ', '').lower()
    return None


def extract_varnames(line):
    """
    Extract variable name(s) from a Fortran declaration line.
    Returns list of variable names (stripped, lowercase for lookup).
    """
    # Find the :: separator
    m = re.search(r'::(.*)', line)
    if not m:
        return []
    rhs = m.group(1).strip()
    # Remove array dimensions and initial values
    # e.g. h(0:nlev) -> h,  alb1(20) = &  -> alb1
    names = []
    for token in re.split(r',', rhs):
        token = token.strip()
        if not token:
            continue
        # Remove (...)  dimensions
        token = re.sub(r'\(.*', '', token).strip()
        # Remove = ... default value
        token = re.sub(r'\s*=.*', '', token).strip()
        # Remove trailing &
        token = token.rstrip('&').strip()
        if token and re.match(r'^[a-zA-Z_]\w*$', token):
            names.append(token)
    return names


def describe_varname(varname, typename, intent):
    """Generate a description for a single variable name."""
    lower = varname.lower()

    # Direct dictionary lookup
    if lower in VAR_DICT:
        return VAR_DICT[lower]

    # Pattern-based generation
    # 'self' → object instance
    if lower == 'self':
        if typename:
            # Extract class/type name
            tm = re.search(r'(?:class|type)\s*\(\s*(\w+)\s*\)', typename, re.IGNORECASE)
            if tm:
                return f'Object instance ({tm.group(1)})'
        return 'Object instance'

    # field_manager, output_manager, etc.
    if 'manager' in lower:
        return f'Manager object ({varname})'

    # _method suffix
    if lower.endswith('_method'):
        base = lower[:-7].replace('_', ' ')
        return f'Method selector for {base}'

    # _type suffix
    if lower.endswith('_type'):
        base = lower[:-5].replace('_', ' ')
        return f'Type selector for {base}'

    # _input suffix
    if lower.endswith('_input'):
        base = lower[:-6].replace('_', ' ')
        return f'Input data object for {base}'

    # _output suffix
    if lower.endswith('_output'):
        base = lower[:-7].replace('_', ' ')
        return f'Output data object for {base}'

    # _file suffix
    if lower.endswith('_file') or lower.endswith('file'):
        return f'File object ({varname})'

    # Stokes drift variables
    if lower.startswith('us') or lower.startswith('vs'):
        return f'Stokes drift component ({varname})'

    # bc / bc_ suffix/prefix
    if lower.startswith('bc') or lower.endswith('_bc') or lower.endswith('bc'):
        return f'Boundary condition value/flux ({varname})'

    # obs suffix → observed profile
    if lower.endswith('obs') or lower.endswith('_obs'):
        base = lower.replace('obs', '').replace('_', '').strip()
        return f'Observed {base} profile'

    # _min / _max suffix
    if lower.endswith('_min'):
        base = lower[:-4].replace('_', ' ')
        return f'Minimum value of {base}'
    if lower.endswith('_max'):
        base = lower[:-4].replace('_', ' ')
        return f'Maximum value of {base}'

    # _old / o suffix → previous time level
    if lower.endswith('_old') or (lower.endswith('o') and len(lower) > 1):
        return f'Previous time-level value of {lower.rstrip("o").upper()}'

    # Capitalisation hint: all-caps are likely physical quantities
    if varname.isupper() and len(varname) <= 4:
        return f'Physical quantity {varname}'

    # Logical flag pattern
    if typename and 'logical' in typename.lower():
        # Convert snake_case to words for readability
        readable = lower.replace('_', ' ')
        return f'Flag: {readable}'

    # Fallback based on intent
    intent_str = intent or 'in'
    return f'{INTENT_FALLBACK.get(intent_str, "Argument")} `{varname}`'


def describe_declaration(line):
    """
    Generate a !! documentation string for a Fortran intent() declaration.
    Handles multi-variable declarations.
    Returns the description string (without the !! prefix).
    """
    intent = get_intent(line)
    varnames = extract_varnames(line)

    if not varnames:
        intent_str = intent or 'in'
        return INTENT_FALLBACK.get(intent_str, 'Argument')

    # Get type string for class/type matching (and logical detection)
    typename = ''
    m = re.match(r'^\s*((?:class|type)\s*\([^)]*\)|logical|integer|real\w*|character\w*)', line, re.IGNORECASE)
    if m:
        typename = m.group(1).lower()

    if len(varnames) == 1:
        return describe_varname(varnames[0], typename, intent)

    # Multiple variables: build a combined description
    parts = []
    for vn in varnames:
        desc = describe_varname(vn, typename, intent)
        # Shorten: if description is generic "Input argument `x`", use just vn
        if desc.startswith('Input argument') or desc.startswith('Output argument') \
                or desc.startswith('Argument'):
            parts.append(f'`{vn}`')
        else:
            parts.append(f'`{vn}`: {desc}')

    # If all parts are just bare variable names, give a group description
    all_bare = all(not p.startswith('`') or ': ' not in p for p in parts)
    if all_bare and len(parts) > 2:
        intent_str = intent or 'in'
        return (INTENT_FALLBACK.get(intent_str, 'Arguments') +
                ': ' + ', '.join(f'`{v}`' for v in varnames))

    return '; '.join(parts)


# ---------------------------------------------------------------------------
# Line-level processing
# ---------------------------------------------------------------------------

INTENT_RE = re.compile(r'intent\s*\(', re.IGNORECASE)


def line_needs_doc(line):
    """Return True if the line has intent() but no !! documentation."""
    stripped = line.rstrip()
    return INTENT_RE.search(stripped) and '!!' not in stripped


def add_inline_doc(line, desc):
    """Append !! description inline to a declaration line."""
    stripped = line.rstrip('\n').rstrip()
    # Check for line continuation &
    if stripped.endswith('&'):
        # Don't add after & – add after stripping trailing &
        return stripped.rstrip('&').rstrip() + '  !! ' + desc + '\n'
    return stripped + '  !! ' + desc + '\n'


def process_file(filepath):
    """Process a single Fortran file, adding !! docs to undocumented intent() lines."""
    path = Path(filepath)
    content = path.read_text(encoding='utf-8', errors='replace')

    # Quick check
    if 'intent(' not in content.lower():
        return False

    lines = content.splitlines(keepends=True)
    output = []
    changed = False

    for line in lines:
        if line_needs_doc(line):
            desc = describe_declaration(line)
            new_line = add_inline_doc(line, desc)
            output.append(new_line)
            changed = True
        else:
            output.append(line)

    if changed:
        path.write_text(''.join(output), encoding='utf-8')
    return changed


if __name__ == '__main__':
    import glob as _glob

    if len(sys.argv) < 2:
        base = Path(__file__).parent
        files = list(base.rglob('*.F90'))
    else:
        files = []
        for pattern in sys.argv[1:]:
            files.extend(Path('.').glob(pattern))

    changed = 0
    for f in sorted(files):
        try:
            if process_file(f):
                print(f'  documented: {f}')
                changed += 1
            else:
                print(f'  skipped:    {f}')
        except Exception as e:
            print(f'  ERROR {f}: {e}', file=sys.stderr)
            import traceback
            traceback.print_exc()

    print(f'\nDone. {changed}/{len(files)} files updated.')
