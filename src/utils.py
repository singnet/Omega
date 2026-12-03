def listNew():
    return []

def listAppend(list, item):
    list.append(item)
    return list

def listSlice(list, start, stop=None):
    return list[start:stop]

def no_value(var):
    # True returned if the variable meets an unassigned condition.
    return var is None or var == "" or var == "none"
