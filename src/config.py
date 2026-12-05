import os
import json
import logging
import pathlib
import re
import yaml

logger = logging.getLogger(__name__)

_REPO = pathlib.Path(__file__).parent.parent.resolve()
_CONFIG = {}
_COMMAND_LINE = {}
_CONFIG_FILE = {}

_INTEGER_LITERAL = re.compile(r"^[+-]?(?:0|[1-9][0-9]*)$")
_FLOAT_LITERAL = re.compile(
    r"^[+-]?(?!0[0-9])(?:(?:[0-9]+\.[0-9]*|\.[0-9]+)(?:[eE][+-]?[0-9]+)?|[0-9]+[eE][+-]?[0-9]+)$"
)

def init_config(command_line):
    """Initialize configuration: drop configuration cache and load
    configuration file"""
    global _CONFIG, _COMMAND_LINE, _CONFIG_FILE
    _CONFIG = {}
    _COMMAND_LINE = command_line_to_dict(command_line)
    _CONFIG_FILE = {}
    default_config_path = _REPO.joinpath("config", "config.yaml")
    config_path = config_get_by_key("config", default_config_path)
    try:
        logger.info(f"Loading configuration from {config_path}")
        with open(config_path, "r") as f:
            _CONFIG_FILE = yaml.safe_load(f)
        if not _CONFIG_FILE:
            _CONFIG_FILE = {}
    except:
        logger.exception(f"Could not load configuration file {config_path}")

def config_get_by_key(key, default=None):
    """Get configuration parameter from the list of sources: (1) command line
    parameters, (2) environment variable with OMEGA_$key name, (3)
    configuration file, (4) use $default value."""
    global _CONFIG, _COMMAND_LINE, _CONFIG_FILE
    if key in _COMMAND_LINE:
        value = _COMMAND_LINE[key]
        expected = default if default is not None else _CONFIG_FILE.get(key)
        if type(expected) in (int, float):
            if value is True:
                raise ValueError(
                    f"{key} requires a numeric value; use {key}=<number>"
                )
            value = _command_line_value(value)
        # A later caller can supply a type that an earlier lookup did not know.
        if key in _CONFIG and type(_CONFIG[key]) is type(value) and _CONFIG[key] == value:
            return _CONFIG[key]
        return _cache_config(key, value, "command line")
    if key in _CONFIG:
        return _CONFIG.get(key)
    envkey = f"OMEGA_{key}"
    if envkey in os.environ:
        return _cache_config(key, os.environ.get(envkey), "environment variable")
    if key in _CONFIG_FILE:
        return _cache_config(key, _CONFIG_FILE.get(key), "config file")
    return _cache_config(key, default, "defaults")

def read_router_catalog(path):
    """Return MeTTa catalog text for parsing with sread."""
    try:
        with open(path, encoding="utf-8") as source:
            catalog = json.load(source)
    except (OSError, ValueError) as e:
        raise ValueError(f"Could not load router catalog {path}: {e}") from e
    
    if not isinstance(catalog, dict):
        raise ValueError("Router catalog must be a JSON object")
    records = []
    for role, record in catalog.items():
        if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", role):
            raise ValueError("Router catalog roles must be symbol names")
        if isinstance(record, dict) and "token" in record:
            raise ValueError(
                f"Router catalog role {role} contains a token field. "
                "Please remove it from the JSON file specified by routerCatalogFile=<path>. "
                "Include only provider, model, and api_token_var for each role, "
                "plus optionally openaiapi_url for OpenAIAPI. "
                "Set the API key in the environment variable named by api_token_var "
                "in standalone mode, or run the main Omega Docker image."
            )
        if not isinstance(record, dict) or any(
            not isinstance(value, str) for value in record.values()
        ):
            raise ValueError("Router catalog records must contain string values")
        fields = []
        for key, value in record.items():
            if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", key):
                raise ValueError("Router catalog fields must be symbol names")
            fields.append(f"({key} {json.dumps(value, ensure_ascii=False)})")
        records.append(f"({role} ({' '.join(fields)}))")
    return "(routerCatalog (" + " ".join(records) + "))"


def _cache_config(key, value, source):
    global _CONFIG
    _CONFIG[key] = value
    logger.info(f"Configuration item resolved using {source}: {key}={value}")
    return value

def _command_line_value(value):
    """Parse a CLI value for a setting known to be numeric."""
    if _INTEGER_LITERAL.fullmatch(value):
        return int(value)
    if _FLOAT_LITERAL.fullmatch(value):
        return float(value)
    return value


def command_line_to_dict(list):
    """Converts list of <key>=<value> pairs into Python dictionary. If
    parameter doesn't include "=" it is added as a boolean value
    <parameter>=True"""
    dict = {}
    for arg in list:
        kv = arg.split("=", 1)
        if len(kv) == 2:
            dict[kv[0]] = kv[1]
        else:
            dict[kv[0]] = True
    return dict
