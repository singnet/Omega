import os
import shutil
import subprocess
import sys
from pathlib import Path

import pytest


REPO_ROOT = Path(__file__).resolve().parents[1]
LAUNCHER = REPO_ROOT / "scripts" / "omega"
IMAGE = "test/omega:new"
MIGRATION_LABEL = "omega.memory-migration"

FAKE_DOCKER = r'''#!/usr/bin/env python3
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

MEMORY_PATH = "/PeTTa/repos/Omega/memory"
root = Path(os.environ["FAKE_DOCKER_ROOT"])
volumes = root / "volumes"
containers = root / "containers"
mounts_dir = root / "mounts"
labels_dir = root / "labels"
args = sys.argv[1:]

with open(root / "calls.log", "a", encoding="utf-8") as log:
    log.write(" ".join(args) + "\n")


def volume(name):
    return volumes / name


def containers_using(name):
    return sorted(
        path.name for path in mounts_dir.iterdir()
        if name in path.read_text().split()
    )


if args[:2] == ["volume", "inspect"]:
    if "--format" in args and (root / "state-volume-label").exists():
        print((root / "state-volume-label").read_text())
    sys.exit(0 if volume(args[-1]).is_dir() else 1)
if args[:2] == ["volume", "create"]:
    if "--label" in args and not volume(args[-1]).exists():
        (root / "state-volume-label").write_text(args[args.index("--label") + 1].split("=")[1])
    volume(args[-1]).mkdir(parents=True, exist_ok=True)
    print(args[2])
    sys.exit(0)
if args[:2] == ["volume", "rm"]:
    if os.environ.get("FAKE_DOCKER_FAIL_VOLUME_RM") or not volume(args[2]).is_dir():
        sys.exit(1)
    users = containers_using(args[2])
    if users:
        ids = ", ".join(format(abs(hash(user)), "x") for user in users)
        print(f"Error response from daemon: remove {args[2]}: volume is in use - [{ids}]", file=sys.stderr)
        sys.exit(1)
    shutil.rmtree(volume(args[2]))
    sys.exit(0)
if args[:1] == ["rm"]:
    name = args[-1]
    if not (containers / name).exists():
        print(f"Error response from daemon: No such container: {name}", file=sys.stderr)
        sys.exit(0 if "-f" in args else 1)
    (containers / name).unlink()
    (mounts_dir / name).unlink(missing_ok=True)
    (labels_dir / name).unlink(missing_ok=True)
    sys.exit(0)
if args[:1] == ["ps"]:
    filters = [args[index + 1].split("=", 1) for index, option in enumerate(args) if option == "--filter"]
    names = sorted(path.name for path in containers.iterdir())
    for key, value in filters:
        if key == "volume":
            names = [user for user in containers_using(value) if user in names]
        elif key == "label":
            names = [name for name in names
                     if (labels_dir / name).exists() and value in (labels_dir / name).read_text().split()]
    print("\n".join(names))
    sys.exit(0)
if args[:2] == ["container", "inspect"]:
    sys.exit(0 if (containers / args[-1]).exists() else 1)
if args[:1] == ["inspect"]:
    state = containers / args[-1]
    if not state.exists():
        sys.exit(1)
    print("true" if state.read_text().strip() == "running" else "false")
    sys.exit(0)
if args[:1] in (["stop"], ["start"]):
    state = containers / args[-1]
    if not state.exists():
        sys.exit(1)
    state.write_text("running" if args[0] == "start" else "exited")
    sys.exit(0)
if args[:1] == ["run"]:
    mounts = {}
    entrypoint = None
    container_name = None
    index = 1
    while index < len(args):
        option = args[index]
        if option in ("--volume", "-v"):
            source, target = args[index + 1].split(":")[:2]
            mounts[target] = source
            index += 2
        elif option == "--mount":
            mount = dict(item.split("=", 1) for item in args[index + 1].split(",") if "=" in item)
            mounts[mount["target"]] = mount["source"]
            index += 2
        elif option in (
            "--entrypoint", "--user", "--group-add", "--network", "-e",
            "--name", "--security-opt", "--tmpfs", "--label"
        ):
            if option == "--entrypoint":
                entrypoint = args[index + 1]
            if option == "--name":
                container_name = args[index + 1]
            index += 2
        elif option.startswith("-"):
            index += 1
        else:
            break
    command = args[index + 1:]
    image = args[index]
    image_cache = root / "cached-images"
    cached_images = image_cache.read_text().splitlines() if image_cache.exists() else []
    pull_policy = next((arg.split("=", 1)[1] for arg in args[:index] if arg.startswith("--pull=")), "missing")
    if pull_policy == "always" or image not in cached_images:
        if pull_policy == "never":
            sys.exit(f"No such image: {image}")
        if (root / "fail-image-pull").exists():
            sys.exit(f"Image pull failed: {image}")
        image_cache.write_text("\n".join([*cached_images, image]) + "\n")
        print(f"Pulled image: {image}", file=sys.stderr)
    sources = set(mounts.values())
    if os.environ.get("FAKE_DOCKER_FAIL_MARKER_CHECK") and "echo migrated" in " ".join(command):
        sys.exit(1)
    if os.environ.get("FAKE_DOCKER_FAIL_COPY") and {"omegaclaw-memory", "omega-memory"} <= sources:
        sys.exit(1)
    for target, source in mounts.items():
        if "/" in source:
            continue
        volume(source).mkdir(parents=True, exist_ok=True)
        if target == MEMORY_PATH and not any(volume(source).iterdir()):
            shutil.copytree(root / "image-memory", volume(source), dirs_exist_ok=True)
    if container_name:
        (containers / container_name).write_text("running")
        (mounts_dir / container_name).write_text(
            "\n".join(source for source in mounts.values() if "/" not in source)
        )
    if entrypoint == "python3":
        transfer_path = str(volume(mounts["/memory-transfer"]))
        command = [argument.replace("/memory-transfer", transfer_path) for argument in command]
        sys.exit(subprocess.run([sys.executable, *command]).returncode)
    if entrypoint == "sh" and command[:1] == ["-c"]:
        script = command[1]
        for target in sorted(mounts, key=len, reverse=True):
            script = re.sub(re.escape(target) + r"(?=[/\"'\s;]|$)", str(volume(mounts[target])), script)
        if MEMORY_PATH not in mounts:
            script = script.replace(MEMORY_PATH, str(root / "image-memory"))
        environment = os.environ.copy()
        environment["TMPDIR"] = str(root)
        if os.environ.get("FAKE_DOCKER_CP_FAILS") and {"omegaclaw-memory", "omega-memory"} <= sources:
            failing_bin = root / "failing-bin"
            failing_bin.mkdir(exist_ok=True)
            failing_cp = failing_bin / "cp"
            failing_cp.write_text(
                "#!/bin/sh\n"
                f"if [ ! -e '{root / 'cp-failed'}' ]; then\n"
                f"    : > '{root / 'cp-failed'}'\n"
                "    echo 'cp: No space left on device' >&2\n"
                "    exit 1\n"
                "fi\n"
                f"exec '{shutil.which('cp')}' \"$@\"\n"
            )
            failing_cp.chmod(0o755)
            environment["PATH"] = f"{failing_bin}{os.pathsep}{environment['PATH']}"
        sys.exit(subprocess.run(["sh", "-c", script], env=environment).returncode)
sys.exit(0)
'''


@pytest.fixture
def docker_root(tmp_path):
    root = tmp_path / "docker"
    (root / "volumes").mkdir(parents=True)
    (root / "containers").mkdir()
    (root / "mounts").mkdir()
    (root / "labels").mkdir()
    (root / "cached-images").write_text(IMAGE + "\n")
    image_memory = root / "image-memory"
    (image_memory / "chroma_db").mkdir(parents=True)
    (image_memory / "history.metta").write_text("")
    (image_memory / "prompt.txt").write_text("omega prompt\n")
    (image_memory / "prompt_ASICloud.txt").write_text("omega asicloud prompt\n")
    (image_memory / "prompt_OpenRouter.txt").write_text("omega openrouter prompt\n")
    (image_memory / "tg_prompt.txt").write_text("omega telegram prompt\n")
    bin_dir = tmp_path / "bin"
    bin_dir.mkdir()
    docker = bin_dir / "docker"
    docker.write_text(FAKE_DOCKER, encoding="utf-8")
    docker.chmod(0o755)
    return root


def _install_omegaclaw(root, running=True):
    old = root / "volumes" / "omegaclaw-memory"
    (old / "chroma_db").mkdir(parents=True)
    (old / "chroma_db" / "chroma.sqlite3").write_text("old long-term memory")
    (old / ".channel").mkdir()
    (old / ".channel" / "authenticated-user.json").write_text('{"user": "owner"}')
    (old / "history.metta").write_text("(old history)\n")
    (old / "prompt.txt").write_text("omegaclaw prompt\n")
    (old / "prompt_ASICloud.txt").write_text("omegaclaw asicloud prompt\n")
    (old / "saved note.txt").write_text("kept by the agent")
    (root / "containers" / "omegaclaw").write_text("running" if running else "exited")
    return old


def _snapshot(directory):
    return {
        str(path.relative_to(directory)): path.read_text() if path.is_file() else None
        for path in sorted(directory.rglob("*"))
    }


def _launcher(root, *arguments, fail_copy=False, fail_cp=False, fail_volume_rm=False, fail_marker_check=False):
    environment = os.environ.copy()
    environment["PATH"] = f"{root.parent / 'bin'}{os.pathsep}{environment['PATH']}"
    environment["FAKE_DOCKER_ROOT"] = str(root)
    environment["ASI_API_KEY"] = "test-token"
    if fail_copy:
        environment["FAKE_DOCKER_FAIL_COPY"] = "1"
    if fail_cp:
        environment["FAKE_DOCKER_CP_FAILS"] = "1"
    if fail_volume_rm:
        environment["FAKE_DOCKER_FAIL_VOLUME_RM"] = "1"
    if fail_marker_check:
        environment["FAKE_DOCKER_FAIL_MARKER_CHECK"] = "1"
    return subprocess.run(
        [str(LAUNCHER), *arguments],
        cwd=REPO_ROOT,
        env=environment,
        capture_output=True,
        text=True,
        check=False,
    )


def _calls(root):
    log = root / "calls.log"
    return log.read_text(encoding="utf-8").splitlines() if log.exists() else []


def _started_agent(root):
    return any(call.startswith("run -d") for call in _calls(root))


def _read(path):
    return path.read_text() if path.is_file() else None


def _container_state(root, name):
    return (root / "containers" / name).read_text()


@pytest.mark.parametrize("command", ["-h", "-v", "stop", "clean"])
def test_non_start_commands_ignore_invalid_embedding_provider(docker_root, monkeypatch, command):
    monkeypatch.setenv("EMBEDDING_PROVIDER", "unsupported")
    (docker_root / "containers" / "omega").write_text("running")
    (docker_root / "volumes" / "omega-memory").mkdir()

    result = _launcher(docker_root, command)

    assert result.returncode == 0, result.stderr


def test_start_rejects_invalid_embedding_provider_before_docker(docker_root, monkeypatch):
    monkeypatch.setenv("EMBEDDING_PROVIDER", "unsupported")

    result = _launcher(docker_root, "start")

    assert result.returncode == 1
    assert not _calls(docker_root)


@pytest.mark.parametrize("channel", ["mattermost", "bogus"])
def test_start_rejects_unsupported_channel_before_docker(docker_root, channel):
    result = _launcher(docker_root, "start", "-t", channel)

    assert result.returncode == 1
    assert f"Unsupported commchannel: {channel}" in result.stderr
    assert not _calls(docker_root)


@pytest.mark.parametrize("channel", ["irc", "telegram", "slack", "websocket", "test"])
def test_start_accepts_supported_channel(docker_root, monkeypatch, channel):
    monkeypatch.setenv("TEST_SERVER_IP", "127.0.0.1")

    result = _launcher(docker_root, "start", "-t", channel)

    assert result.returncode == 0, result.stderr
    assert _started_agent(docker_root)


@pytest.mark.parametrize("interrupted", [False, True])
def test_migration_recovery_links_use_release_tag(docker_root, interrupted):
    if interrupted:
        _interrupted_migration(docker_root, image_files=True)
    else:
        _install_omegaclaw(docker_root)

    result = _launcher(docker_root, "start", "-d", IMAGE)

    assert result.returncode == 0, result.stderr
    links = [
        line.removeprefix("Recovery instructions: ")
        for line in result.stderr.splitlines()
        if line.startswith("Recovery instructions: ")
    ]
    expected = (
        "https://github.com/singnet/Omega/blob/v0.1.22/"
        "docs/reference-memory-migration.md#recovering-an-interrupted-memory-migration"
    )
    assert links == [expected] * (2 if interrupted else 1)


def test_first_start_copies_old_memory_except_prompts(docker_root):
    _install_omegaclaw(docker_root)

    result = _launcher(docker_root, "start", "-d", IMAGE)

    assert result.returncode == 0, result.stderr
    new = docker_root / "volumes" / "omega-memory"
    assert _read(new / "history.metta") == "(old history)\n"
    assert _read(new / "chroma_db" / "chroma.sqlite3") == "old long-term memory"
    assert _read(new / ".channel" / "authenticated-user.json") == '{"user": "owner"}'
    assert _read(new / "saved note.txt") == "kept by the agent"
    assert _read(new / "prompt.txt") == "omega prompt\n"
    assert _read(new / "prompt_ASICloud.txt") == "omega asicloud prompt\n"
    assert _read(new / "tg_prompt.txt") == "omega telegram prompt\n"
    assert any("--volume omega-state:/var/lib/omega-state" in call for call in _calls(docker_root))
    assert _started_agent(docker_root)


def test_first_start_keeps_old_volume_contents(docker_root):
    old = _install_omegaclaw(docker_root)
    before = _snapshot(old)

    result = _launcher(docker_root, "start", "-d", IMAGE)

    assert result.returncode == 0, result.stderr
    after = _snapshot(old)
    assert {path: after[path] for path in before} == before


def test_first_start_stops_running_old_container_before_copy(docker_root):
    _install_omegaclaw(docker_root, running=True)

    result = _launcher(docker_root, "start", "-d", IMAGE)

    assert result.returncode == 0, result.stderr
    assert _container_state(docker_root, "omegaclaw") == "exited"
    calls = _calls(docker_root)
    assert calls.index("stop omegaclaw") < calls.index("volume create omega-memory")


def test_stopped_old_container_stays_stopped(docker_root):
    _install_omegaclaw(docker_root, running=False)

    result = _launcher(docker_root, "start", "-d", IMAGE)

    assert result.returncode == 0, result.stderr
    assert _container_state(docker_root, "omegaclaw") == "exited"
    assert _read(docker_root / "volumes" / "omega-memory" / "history.metta") == "(old history)\n"


def test_start_after_clean_does_not_bring_old_memory_back(docker_root):
    _install_omegaclaw(docker_root)
    assert _launcher(docker_root, "start", "-d", IMAGE).returncode == 0
    assert (docker_root / "volumes" / "omega-state").exists()
    assert _launcher(docker_root, "clean").returncode == 0
    assert not (docker_root / "volumes" / "omega-state").exists()

    result = _launcher(docker_root, "start", "-d", IMAGE)

    assert result.returncode == 0, result.stderr
    assert _read(docker_root / "volumes" / "omega-memory" / "history.metta") == ""


def test_existing_new_volume_is_left_untouched(docker_root):
    _install_omegaclaw(docker_root)
    new = docker_root / "volumes" / "omega-memory"
    new.mkdir()
    (new / "history.metta").write_text("(new history)\n")

    result = _launcher(docker_root, "start", "-d", IMAGE)

    assert result.returncode == 0, result.stderr
    assert _snapshot(new) == {"history.metta": "(new history)\n"}
    assert _container_state(docker_root, "omegaclaw") == "running"


def test_start_replaces_existing_prompts(docker_root):
    memory = docker_root / "volumes" / "omega-memory"
    memory.mkdir()
    existing = ["prompt.txt", "prompt_ASICloud.txt", "prompt_OpenRouter.txt", "tg_prompt.txt"]
    for name in existing:
        (memory / name).write_text("old prompt")

    result = _launcher(docker_root, "start", "-d", IMAGE)

    assert result.returncode == 0, result.stderr
    for name in existing:
        assert _read(memory / name) == _read(docker_root / "image-memory" / name)


def test_without_old_volume_agent_starts_on_image_memory(docker_root):
    result = _launcher(docker_root, "start", "-d", IMAGE)

    assert result.returncode == 0, result.stderr
    assert _started_agent(docker_root)
    assert _snapshot(docker_root / "volumes" / "omega-memory") == _snapshot(docker_root / "image-memory")
    assert not (docker_root / "volumes" / "omegaclaw-memory").exists()


def _memory_import_arguments(docker_root, tmp_path):
    transfer = docker_root / "volumes" / "omega-memory-transfer"
    transfer.mkdir()
    (transfer / "memory.tar.gz").touch()
    return (
        "start",
        "-d",
        IMAGE,
        "--memory-import",
        "memory.tar.gz",
    )


def test_memory_import_skips_migration(docker_root, tmp_path):
    _install_omegaclaw(docker_root)

    result = _launcher(docker_root, *_memory_import_arguments(docker_root, tmp_path))

    assert result.returncode == 0, result.stderr
    assert _read(docker_root / "volumes" / "omega-memory" / "history.metta") == ""
    assert _container_state(docker_root, "omegaclaw") == "running"


def test_missing_memory_import_does_not_replace_agent_container(docker_root):
    (docker_root / "containers" / "omega").write_text("running")

    result = _launcher(docker_root, "start", "-d", IMAGE, "--memory-import", "missing.tar.gz")

    assert result.returncode != 0
    assert "archive not found or unreadable" in result.stderr
    assert "rm -f omega" not in _calls(docker_root)
    assert not _started_agent(docker_root)


@pytest.mark.parametrize("command", ["memory-upload", "memory-download"])
@pytest.mark.parametrize("image_state", ["cached", "missing", "pull-failed"])
def test_archive_transfers_handle_image_availability(docker_root, command, image_state):
    transfer = docker_root / "volumes" / "omega-memory-transfer"
    transfer.mkdir()
    archive = transfer / "memory.tar.gz"
    host_archive = docker_root.parent / archive.name
    if command == "memory-upload":
        source, destination = host_archive, archive
        arguments = [str(source)]
    else:
        source, destination = archive, host_archive
        arguments = [archive.name, str(destination)]
    content = b"memory archive\x00\xff\n"
    source.write_bytes(content)
    if image_state != "cached":
        (docker_root / "cached-images").unlink()
    if image_state != "missing":
        (docker_root / "fail-image-pull").touch()

    result = _launcher(docker_root, command, *arguments, "-d", IMAGE)

    if image_state == "pull-failed":
        assert result.returncode != 0
        assert "Image pull failed" in result.stderr
        assert not destination.exists()
    else:
        assert result.returncode == 0, result.stderr
        assert ("Pulled image:" in result.stderr) == (image_state == "missing")
        assert destination.read_bytes() == content
    assert source.read_bytes() == content


def test_memory_delete_preserves_other_archives_and_live_memory(docker_root, monkeypatch):
    transfer = docker_root / "volumes" / "custom-archives"
    transfer.mkdir()
    (transfer / "memory.tar.gz").write_bytes(b"delete this archive")
    (transfer / "kept.tar.gz").write_bytes(b"keep this archive")
    live_memory = docker_root / "volumes" / "omega-memory"
    live_memory.mkdir()
    (live_memory / "history.metta").write_text("keep live memory")
    monkeypatch.delenv("OPENAI_API_KEY", raising=False)

    result = _launcher(
        docker_root, "memory-delete", "memory.tar.gz", "-d", IMAGE,
        "--memory-transfer-volume", "custom-archives", "-p", "OpenAI",
    )

    assert result.returncode == 0, result.stderr
    assert [path.name for path in transfer.iterdir()] == ["kept.tar.gz"]
    assert (transfer / "kept.tar.gz").read_bytes() == b"keep this archive"
    assert _read(live_memory / "history.metta") == "keep live memory"
    assert not _started_agent(docker_root)


@pytest.mark.parametrize("kind", ["missing", "directory", "symlink", "dangling-symlink"])
def test_memory_delete_rejects_non_regular_archives(docker_root, kind):
    transfer = docker_root / "volumes" / "omega-memory-transfer"
    transfer.mkdir()
    archive = transfer / "memory.tar.gz"
    outside = docker_root.parent / "outside.tar.gz"
    outside.write_bytes(b"keep outside file")
    if kind == "directory":
        archive.mkdir()
    elif kind == "symlink":
        archive.symlink_to(outside)
    elif kind == "dangling-symlink":
        archive.symlink_to(docker_root.parent / "missing.tar.gz")
    before = set(transfer.iterdir())

    result = _launcher(docker_root, "memory-delete", archive.name, "-d", IMAGE)

    assert result.returncode != 0
    assert "Archive not found" in result.stderr
    assert "Deleted" not in result.stdout
    assert set(transfer.iterdir()) == before
    assert outside.read_bytes() == b"keep outside file"


def test_memory_delete_requires_an_existing_volume(docker_root):
    result = _launcher(docker_root, "memory-delete", "memory.tar.gz", "-d", IMAGE)

    assert result.returncode != 0
    assert "Memory transfer volume not found" in result.stderr
    assert not (docker_root / "volumes" / "omega-memory-transfer").exists()
    assert not any(call.startswith("run ") for call in _calls(docker_root))


def test_failed_copy_restores_previous_state(docker_root):
    old = _install_omegaclaw(docker_root, running=True)
    before = _snapshot(old)

    result = _launcher(docker_root, "start", "-d", IMAGE, fail_copy=True)

    assert result.returncode != 0
    assert not (docker_root / "volumes" / "omega-memory").exists()
    assert _container_state(docker_root, "omegaclaw") == "running"
    assert _snapshot(old) == before
    assert not _started_agent(docker_root)


def test_failed_file_copy_restores_previous_state(docker_root):
    old = _install_omegaclaw(docker_root, running=True)
    before = _snapshot(old)

    result = _launcher(docker_root, "start", "-d", IMAGE, fail_cp=True)

    assert result.returncode != 0
    assert not (docker_root / "volumes" / "omega-memory").exists()
    assert _container_state(docker_root, "omegaclaw") == "running"
    assert _snapshot(old) == before
    assert not _started_agent(docker_root)


def test_telegram_prompt_comes_from_image(docker_root):
    old = _install_omegaclaw(docker_root)
    (old / "tg_prompt.txt").write_text("dev build telegram prompt\n")

    result = _launcher(docker_root, "start", "-d", IMAGE)

    assert result.returncode == 0, result.stderr
    assert _read(docker_root / "volumes" / "omega-memory" / "tg_prompt.txt") == "omega telegram prompt\n"


def test_image_without_omega_memory_layout_aborts(docker_root):
    old = _install_omegaclaw(docker_root, running=True)
    before = _snapshot(old)
    shutil.rmtree(docker_root / "image-memory")
    (docker_root / "image-memory").mkdir()

    result = _launcher(docker_root, "start", "-d", IMAGE)

    assert result.returncode != 0
    assert not (docker_root / "volumes" / "omega-memory").exists()
    assert _container_state(docker_root, "omegaclaw") == "running"
    assert _snapshot(old) == before
    assert not _started_agent(docker_root)


def _interrupted_migration(root, image_files):
    old = _install_omegaclaw(root, running=False)
    (old / ".migration-started").write_text("")
    new = root / "volumes" / "omega-memory"
    new.mkdir()
    if image_files:
        shutil.copytree(root / "image-memory", new, dirs_exist_ok=True)
    return old, new


def test_interrupted_copy_is_redone(docker_root):
    old, new = _interrupted_migration(docker_root, image_files=True)

    result = _launcher(docker_root, "start", "-d", IMAGE)

    assert result.returncode == 0, result.stderr
    assert _read(new / "history.metta") == "(old history)\n"
    assert _read(new / "chroma_db" / "chroma.sqlite3") == "old long-term memory"
    assert _read(new / "prompt.txt") == "omega prompt\n"
    assert (old / ".migrated-to-omega").exists()
    assert _started_agent(docker_root)


def _container_on_volume(root, name, state, volume_names, label=None):
    (root / "containers" / name).write_text(state)
    (root / "mounts" / name).write_text(volume_names)
    if label:
        (root / "labels" / name).write_text(label)


@pytest.mark.parametrize("state", ["exited", "running"])
def test_interrupted_copy_is_redone_while_omega_container_holds_new_volume(docker_root, state):
    old, new = _interrupted_migration(docker_root, image_files=True)
    _container_on_volume(docker_root, "omega", state, "omega-memory")

    result = _launcher(docker_root, "start", "-d", IMAGE)

    assert result.returncode == 0, result.stderr
    assert "volume is in use" not in result.stderr
    assert "Removed container omega, it used the partly copied volume omega-memory" in result.stdout
    assert _read(new / "history.metta") == "(old history)\n"
    assert _read(new / "chroma_db" / "chroma.sqlite3") == "old long-term memory"
    assert (old / ".migrated-to-omega").exists()
    assert _started_agent(docker_root)


def test_interrupted_copy_names_other_containers_on_new_volume(docker_root):
    old, new = _interrupted_migration(docker_root, image_files=True)
    _container_on_volume(docker_root, "omega-leftover", "exited", "omega-memory")
    before = _snapshot(new)

    result = _launcher(docker_root, "start", "-d", IMAGE)

    assert result.returncode != 0
    assert "omega-leftover" in result.stderr
    assert _snapshot(new) == before
    assert (docker_root / "containers" / "omega-leftover").exists()
    assert not (old / ".migrated-to-omega").exists()
    assert not _started_agent(docker_root)


def test_interrupted_copy_keeps_omega_while_another_container_holds_the_volume(docker_root):
    old, new = _interrupted_migration(docker_root, image_files=True)
    _container_on_volume(docker_root, "omega", "running", "omega-memory")
    _container_on_volume(docker_root, "omega-leftover", "exited", "omega-memory")
    before = _snapshot(new)

    result = _launcher(docker_root, "start", "-d", IMAGE)

    assert result.returncode != 0
    assert "it is used by containers: omega-leftover." in result.stderr
    assert _container_state(docker_root, "omega") == "running"
    assert _snapshot(new) == before
    assert not _started_agent(docker_root)


def test_interrupted_copy_removes_leftover_copy_containers(docker_root):
    old, new = _interrupted_migration(docker_root, image_files=True)
    _container_on_volume(docker_root, "musing_haslett", "running", "omegaclaw-memory omega-memory", label=MIGRATION_LABEL)

    result = _launcher(docker_root, "start", "-d", IMAGE)

    assert result.returncode == 0, result.stderr
    assert _read(new / "history.metta") == "(old history)\n"
    assert (old / ".migrated-to-omega").exists()
    assert not (docker_root / "containers" / "musing_haslett").exists()
    assert _started_agent(docker_root)


def test_interrupted_copy_keeps_labelled_containers_on_other_volumes(docker_root):
    old, new = _interrupted_migration(docker_root, image_files=True)
    _container_on_volume(docker_root, "other_copier", "running", "omegaclaw-memory", label=MIGRATION_LABEL)

    result = _launcher(docker_root, "start", "-d", IMAGE)

    assert result.returncode == 0, result.stderr
    assert _read(new / "history.metta") == "(old history)\n"
    assert (docker_root / "containers" / "other_copier").exists()


def test_migration_containers_carry_the_label(docker_root):
    _install_omegaclaw(docker_root)

    result = _launcher(docker_root, "start", "-d", IMAGE)

    assert result.returncode == 0, result.stderr
    helper_runs = [
        call for call in _calls(docker_root)
        if call.startswith("run --rm") and "--entrypoint sh " in call
        and "omega-memory:/target" not in call
    ]
    assert len(helper_runs) >= 4
    assert all(f"--label {MIGRATION_LABEL}" in call for call in helper_runs)


def test_memory_import_replaces_an_interrupted_copy(docker_root, tmp_path):
    old, new = _interrupted_migration(docker_root, image_files=True)
    (new / "history.metta").write_text("(partly copied)\n")
    _container_on_volume(docker_root, "omega", "exited", "omega-memory")

    result = _launcher(docker_root, *_memory_import_arguments(docker_root, tmp_path))

    assert result.returncode == 0, result.stderr
    assert _read(new / "history.metta") == ""
    assert not (old / ".migration-started").exists()
    assert not (old / ".migrated-to-omega").exists()
    assert _started_agent(docker_root)

    (new / "history.metta").write_text("(imported and used)\n")
    again = _launcher(docker_root, "start", "-d", IMAGE)

    assert again.returncode == 0, again.stderr
    assert _read(new / "history.metta") == "(imported and used)\n"


@pytest.mark.parametrize(("flag", "preserved_file", "import_env"), [
    ("--only-history", "chroma_db/chroma.sqlite3", "MEMORY_IMPORT_NO_VECTOR=1"),
    ("--only-vector", "history.metta", "MEMORY_IMPORT_NO_HISTORY=1"),
])
def test_partial_import_after_interruption_keeps_unselected_memory(
    docker_root, tmp_path, flag, preserved_file, import_env
):
    old, new = _interrupted_migration(docker_root, image_files=True)
    preserved = new / preserved_file
    contents = b"current memory on the new volume\n"
    preserved.write_bytes(contents)

    result = _launcher(docker_root, *_memory_import_arguments(docker_root, tmp_path), flag)

    assert result.returncode == 0, result.stderr
    assert preserved.is_file() and preserved.read_bytes() == contents
    assert not (old / ".migration-started").exists()
    assert any(call.startswith("run -d") and import_env in call.split() for call in _calls(docker_root))

    again = _launcher(docker_root, "start", "-d", IMAGE)

    assert again.returncode == 0, again.stderr
    assert preserved.read_bytes() == contents


def test_memory_import_keeps_the_interrupted_state_when_the_volume_cannot_be_removed(docker_root, tmp_path):
    old, new = _interrupted_migration(docker_root, image_files=True)
    (new / "history.metta").write_text("(partly copied)\n")

    result = _launcher(docker_root, *_memory_import_arguments(docker_root, tmp_path), fail_volume_rm=True)

    assert result.returncode != 0
    assert (old / ".migration-started").exists()
    assert _read(new / "history.metta") == "(partly copied)\n"
    assert not _started_agent(docker_root)


def test_run_interrupted_before_the_image_files_is_redone(docker_root):
    old, new = _interrupted_migration(docker_root, image_files=False)

    result = _launcher(docker_root, "start", "-d", IMAGE)

    assert result.returncode == 0, result.stderr
    assert _read(new / "history.metta") == "(old history)\n"
    assert _read(new / "prompt.txt") == "omega prompt\n"
    assert _started_agent(docker_root)


def test_start_marker_stays_out_of_new_volume(docker_root):
    _install_omegaclaw(docker_root)

    result = _launcher(docker_root, "start", "-d", IMAGE)

    assert result.returncode == 0, result.stderr
    assert not (docker_root / "volumes" / "omega-memory" / ".migration-started").exists()


def test_copy_is_redone_after_new_volume_could_not_be_removed(docker_root):
    old = _install_omegaclaw(docker_root, running=True)

    failed = _launcher(docker_root, "start", "-d", IMAGE, fail_copy=True, fail_volume_rm=True)

    assert failed.returncode != 0
    assert (old / ".migration-started").exists()
    assert not _started_agent(docker_root)

    result = _launcher(docker_root, "start", "-d", IMAGE)

    assert result.returncode == 0, result.stderr
    assert _read(docker_root / "volumes" / "omega-memory" / "history.metta") == "(old history)\n"
    assert _started_agent(docker_root)


def test_start_stops_when_markers_cannot_be_read(docker_root):
    _, new = _interrupted_migration(docker_root, image_files=True)
    before = _snapshot(new)

    result = _launcher(docker_root, "start", "-d", IMAGE, fail_marker_check=True)

    assert result.returncode != 0
    assert not _started_agent(docker_root)
    assert _snapshot(new) == before


def test_memory_import_stops_when_markers_cannot_be_read(docker_root, tmp_path):
    old, new = _interrupted_migration(docker_root, image_files=True)
    (new / "history.metta").write_text("(partly copied)\n")
    before = _snapshot(new)

    result = _launcher(docker_root, *_memory_import_arguments(docker_root, tmp_path), fail_marker_check=True)

    assert result.returncode != 0
    assert "Could not read the migration markers" in result.stderr
    assert (old / ".migration-started").exists()
    assert _snapshot(new) == before
    assert not _started_agent(docker_root)


@pytest.mark.parametrize("history", ["(old hi", None])
def test_interrupted_copy_with_partly_copied_history_is_redone(docker_root, history):
    old, new = _interrupted_migration(docker_root, image_files=True)
    if history is None:
        (new / "history.metta").unlink()
    else:
        (new / "history.metta").write_text(history)

    result = _launcher(docker_root, "start", "-d", IMAGE)

    assert result.returncode == 0, result.stderr
    assert _read(new / "history.metta") == "(old history)\n"
    assert (old / ".migrated-to-omega").exists()
    assert _started_agent(docker_root)


@pytest.mark.parametrize("history", ["(imported and used)\n", "(old history)\n(used after import)\n"])
def test_interrupted_copy_keeps_memory_that_is_not_a_partial_copy(docker_root, history):
    old, new = _interrupted_migration(docker_root, image_files=True)
    (new / "history.metta").write_text(history)
    _container_on_volume(docker_root, "omega", "exited", "omega-memory")
    before = _snapshot(new)

    result = _launcher(docker_root, "start", "-d", IMAGE)

    assert result.returncode != 0
    assert "docker volume rm omega-memory" in result.stderr
    assert ".migration-started" in result.stderr
    assert _snapshot(new) == before
    assert (old / ".migration-started").exists()
    assert _container_state(docker_root, "omega") == "exited"
    assert not _started_agent(docker_root)


def test_unlabeled_state_volume_is_preserved(docker_root):
    archive = docker_root / "volumes" / "omega-state" / "backup.tar.gz"
    archive.parent.mkdir()
    archive.write_bytes(b"archive")
    (docker_root / "volumes" / "omega-memory").mkdir()
    assert _launcher(docker_root, "start", "-d", IMAGE).returncode != 0
    assert not _started_agent(docker_root)
    assert _launcher(docker_root, "clean").returncode == 0
    assert archive.read_bytes() == b"archive"


def test_start_selects_binding_secret(docker_root, monkeypatch):
    def start_secret(*options):
        result = _launcher(docker_root, "start", "-d", IMAGE, *options)
        assert result.returncode == 0, result.stderr
        run = next(call for call in reversed(_calls(docker_root)) if call.startswith("run -d"))
        return run.split("OMEGA_AUTH_SECRET=", 1)[1].split()[0]

    monkeypatch.delenv("OMEGA_AUTH_SECRET", raising=False)
    generated = {start_secret() for _ in range(3)}
    assert len(generated) > 1
    assert all(len(code) == 6 and code.isascii() and code.isdigit() for code in generated)

    monkeypatch.setenv("OMEGA_AUTH_SECRET", "configured-secret")
    assert start_secret() == "configured-secret"
    assert start_secret("-s", "command-line-secret") == "command-line-secret"
