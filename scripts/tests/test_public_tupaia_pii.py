"""Guards what builds into `public_tupaia`.

Tupaia reads `public_tupaia` on the analytics replica, so a model built there must carry no direct
identifier: its properties set `pii: false`. A model lands there when its folder's `+schema` in
dbt_project.yml names `public_tupaia`, or when its own `config(schema=...)` does.
"""

import re
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[2]
SCHEMA = "public_tupaia"
CONFIG_SCHEMA = re.compile(r"\bschema\s*=\s*\(?[^,)]*" + SCHEMA)


def _project():
    return yaml.safe_load((ROOT / "dbt_project.yml").read_text(encoding="utf-8"))


def _folder_schemas(project):
    """{folder path relative to a model path: its +schema}, for every folder that sets one."""
    schemas = {}

    def walk(node, parts):
        if "+schema" in node:
            schemas[parts] = str(node["+schema"])
        for key, child in node.items():
            if not key.startswith("+") and isinstance(child, dict):
                walk(child, parts + (key,))

    walk(project.get("models", {}).get(project["name"], {}), ())
    return schemas


def _models(project):
    """(model name, path) for every model SQL file under the model paths."""
    for folder in project.get("model-paths", ["models"]):
        for path in sorted((ROOT / folder).rglob("*.sql")):
            yield path.stem, path, path.relative_to(ROOT / folder).parent.parts


def _builds_into_public_tupaia(path, folder, schemas):
    if CONFIG_SCHEMA.search(path.read_text(encoding="utf-8")):
        return True
    # The deepest folder setting +schema wins, as in dbt.
    deepest = max(
        ((parts, schema) for parts, schema in schemas.items() if folder[: len(parts)] == parts),
        key=lambda item: len(item[0]),
        default=None,
    )
    return deepest is not None and SCHEMA in deepest[1]


def _pii(project):
    """{model name: its config.meta.pii} across every property file under the model paths."""
    flags = {}
    for folder in project.get("model-paths", ["models"]):
        for path in sorted((ROOT / folder).rglob("*.yml")):
            for model in (yaml.safe_load(path.read_text(encoding="utf-8")) or {}).get("models") or []:
                meta = (model.get("config") or {}).get("meta") or {}
                if "pii" in meta:
                    flags[model["name"]] = meta["pii"]
    return flags


def _public_tupaia_models():
    project = _project()
    schemas = _folder_schemas(project)
    return [
        (name, path)
        for name, path, folder in _models(project)
        if _builds_into_public_tupaia(path, folder, schemas)
    ]


def test_models_building_into_public_tupaia_are_found():
    names = {name for name, _ in _public_tupaia_models()}

    assert "metric__birth" in names, "the metrics folder no longer resolves to public_tupaia"
    assert "ds__ehr_use_monthly" in names, "a model's own config(schema=...) is no longer detected"


def test_no_model_building_into_public_tupaia_is_pii():
    flags = _pii(_project())
    offending = [
        f"{path.relative_to(ROOT).as_posix()}: pii is {flags.get(name, 'not set')}"
        for name, path in _public_tupaia_models()
        if flags.get(name) is not False
    ]

    assert not offending, (
        f"models building into {SCHEMA}, which Tupaia reads, must set config.meta.pii: false:\n"
        + "\n".join(offending)
    )
