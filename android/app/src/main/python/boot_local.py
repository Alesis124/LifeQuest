"""Called only after the APK has verified the installed data."""
import os

def configure(directory, language="", revision=0):
    os.environ["LIFEQUEST_DATA"] = directory
    import language_pack
    language_pack.activate(language, revision)


def release_data():
    """Called on the sole inference worker before switching or removing packs."""
    import sys

    for module, attribute in (
        ("language40", "vocabulary"),
        ("expressions42", "known"),
        ("intent13", "model"),
        ("neural", "load"),
        ("mobile40", "_open"),
    ):
        cached = getattr(sys.modules.get(module), attribute, None)
        if cached is not None:
            cached.cache_clear()
