"""Called only after the APK has verified the installed data."""
import os

def configure(directory):
    os.environ["LIFEQUEST_DATA"] = directory
