import os


def unset_openai_credentials() -> None:
    for name in ("OPENAI_API_KEY", "OPENAI_ADMIN_KEY"):
        os.environ.pop(name, None)
