from collections.abc import Iterable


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
