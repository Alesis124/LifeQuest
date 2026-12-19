"""Paths for the optional, verified model data. Python code stays in the APK."""
import os
from pathlib import Path
ROOT = Path(os.environ.get("LIFEQUEST_DATA", Path(__file__).parent))
