"""GOTM's Fortran output (standard output and error) sent to a Python logger."""

import contextlib
import logging
import sys
import tempfile

from . import _gotm

_depth = 0


class FortranOutput:
    """Capture what Fortran writes while the context is active and send it to ``log``,
    line by line: lines with "FATAL" as errors, with "WARNING" as warnings, the rest
    as info. If Fortran stops the process during a capture, the captured output is
    written to the original standard error."""

    def __init__(self, log: logging.Logger):
        self.log = log
        self._file = tempfile.TemporaryFile()

    @contextlib.contextmanager
    def __call__(self):
        global _depth
        if _depth > 0 or self._file is None:
            yield
            return
        sys.stdout.flush()
        sys.stderr.flush()
        _gotm.capture_begin(self._file.fileno())
        _depth += 1
        try:
            yield
        finally:
            _depth -= 1
            _gotm.capture_end()
            self._emit()

    def _emit(self):
        self._file.seek(0)
        text = self._file.read().decode(errors="replace")
        for line in text.splitlines():
            line = line.rstrip()
            if not line:
                continue
            upper = line.upper()
            if "FATAL" in upper:
                self.log.error(line)
            elif "WARNING" in upper:
                self.log.warning(line)
            else:
                self.log.info(line)

    def close(self):
        if self._file is not None:
            self._file.close()
            self._file = None
