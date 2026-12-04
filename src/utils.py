import sys
from collections.abc import Iterable
from pathlib import Path


def ensureProjectRootOnPythonPath() -> None:
    """Make Omega's package imports independent of PeTTa import side effects."""
    project_root = str(Path(__file__).resolve().parent.parent)
    if project_root not in sys.path:
        sys.path.insert(0, project_root)


def listNew():
    return []

def listAppend(list, item):
    list.append(item)
    return list

def listSlice(list, start, stop=None):
    return list[start:stop]


def pyStr(items: Iterable[object]) -> str:
    """Concatenate the Python string representation of each item."""
    return "".join(str(item) for item in items)
