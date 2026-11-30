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
