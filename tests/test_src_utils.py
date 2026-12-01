import sys
from pathlib import Path

from src import utils


class Printable:
    def __str__(self) -> str:
        return "custom"


def test_py_str_concatenates_mixed_values():
    assert utils.pyStr(["provider=", "OpenAI", " retries=", 3]) == (
        "provider=OpenAI retries=3"
    )


def test_py_str_uses_each_items_string_representation():
    assert utils.pyStr([Printable(), None]) == "customNone"


def test_py_str_accepts_an_empty_iterable():
    assert utils.pyStr([]) == ""


def test_project_root_python_path_bootstrap_is_idempotent(monkeypatch):
    project_root = str(Path(utils.__file__).resolve().parent.parent)
    path_without_project = [entry for entry in sys.path if entry != project_root]
    monkeypatch.setattr(sys, "path", path_without_project)

    utils.ensureProjectRootOnPythonPath()
    utils.ensureProjectRootOnPythonPath()

    assert sys.path[0] == project_root
    assert sys.path.count(project_root) == 1
