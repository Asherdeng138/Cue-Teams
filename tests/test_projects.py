"""Project boundaries must save edits and keep old reader results out of new meetings."""
from __future__ import annotations

import copy
import json
from pathlib import Path
from tkinter import Toplevel

import pytest

import teams_app
from save_settings import recording_file


@pytest.fixture
def app(tk_root, tmp_path, monkeypatch):
    config = copy.deepcopy(teams_app.cfg.get_config())
    config.pop("teams_save", None)
    monkeypatch.setattr(teams_app.cfg, "get_config", lambda: copy.deepcopy(config))
    monkeypatch.setattr(teams_app.cfg, "save_config", lambda value: None)
    top = Toplevel(tk_root)
    instance = teams_app.TeamsApp(top)
    instance.save_folder_var.set(str(tmp_path))
    instance.filename_var.set("First meeting")
    monkeypatch.setattr(instance, "_confirm_capture_notice", lambda: True)
    monkeypatch.setattr(instance, "_poll", lambda: None)
    yield instance
    instance.running = False
    top.destroy()


def snapshot(text="First meeting content."):
    return json.dumps({"schema": "cue.teams.v1", "window_key": "same-window",
                       "entries": [{"id": "a", "speaker": "Example Alice", "text": text}]})


def record(app):
    app.start()
    app._handle_extract(snapshot())
    return app.session_path


def test_close_saves_last_edit_and_keeps_application_open(app):
    original = record(app)
    app.text.insert("end", "\nA final manual correction.")
    assert app.close_project()
    assert app.root.winfo_exists() and not app.running and not app._project_open
    assert app.session_path is None and not app.captured and not app._teams_ledger.entries
    assert app.text.get("1.0", "end-1c") == ""
    assert "A final manual correction." in recording_file(original, ".txt").read_text(encoding="utf-8")
    assert "A final manual correction." in json.loads(recording_file(original, ".json").read_text(encoding="utf-8"))["transcript"]
    assert app.empty_title.cget("text") == "项目已关闭"
    app.start_btn.invoke()
    assert not app.running


def test_new_project_saves_running_meeting_and_keeps_save_folder(app):
    original = record(app)
    old_name = app.filename_var.get()
    folder = app.save_folder_var.get()
    assert app.new_project()
    assert app._project_open and not app.running and not app.captured
    assert app.filename_var.get() != old_name and app.save_folder_var.get() == folder
    assert app.session_path is None and app._entry_tags == []
    app.start()
    app._handle_extract(snapshot("Second meeting content."))
    assert app.session_path != original and len(app.captured) == 1
    assert "First meeting content." not in app.text.get("1.0", "end-1c")
    assert "Second meeting content." not in recording_file(original, ".txt").read_text(encoding="utf-8")
    assert "First meeting content." not in recording_file(app.session_path, ".txt").read_text(encoding="utf-8")


@pytest.mark.parametrize("action", ["close_project", "new_project"])
def test_save_failure_does_not_clear_or_replace_project(app, tmp_path, monkeypatch, action):
    record(app)
    blocked = tmp_path / "blocked"
    blocked.write_text("Not a directory")
    app.session_path = blocked / "meeting"
    original_name = app.filename_var.get()
    errors = []
    monkeypatch.setattr(teams_app.messagebox, "showerror", lambda *a, **k: errors.append(a))
    assert getattr(app, action)() is False
    assert app._project_open and app.captured and app._autosave_failed and errors
    assert app.filename_var.get() == original_name
    assert "First meeting content." in app.text.get("1.0", "end-1c")
    app.session_path = tmp_path / "rescued"
    assert app.close_project()
    assert "First meeting content." in (tmp_path / "rescued.txt").read_text(encoding="utf-8")


def test_late_result_from_closed_project_cannot_enter_new_project(app):
    record(app)
    generation = app._generation
    assert app.close_project()
    assert app.new_project()
    app.start()
    app.queue.put(("teams", (generation, "ok", snapshot("Stale caption."))))
    app._drain_queue()
    assert app.captured == []
    app.queue.put(("teams", (app._generation, "ok", snapshot("Current caption."))))
    app._drain_queue()
    assert app.captured == [("Example Alice", "Current caption.")]


def test_manually_entered_text_is_saved_before_project_close(app):
    app.text.insert("1.0", "A manually entered project note.")
    assert app.close_project()
    path = recording_file(Path(app.save_folder_var.get()) / "First meeting", ".txt")
    assert path.read_text(encoding="utf-8").strip() == "A manually entered project note."


def test_empty_project_closes_without_creating_files_and_can_reopen(app, tmp_path):
    assert app.close_project() and app.close_project()
    assert list(tmp_path.iterdir()) == []
    assert app.new_project()
    name = app.filename_var.get()
    assert app.new_project() and app.filename_var.get() != name
    assert not app.running and not app.captured


def test_project_buttons_work_and_fit_small_window(app):
    app.root.geometry("940x650")
    app.root.deiconify()
    app.root.update()
    for button in (app.new_project_btn, app.close_project_btn):
        assert button.winfo_ismapped()
        assert button.winfo_rootx() >= app.root.winfo_rootx()
        assert button.winfo_rootx() + button.winfo_width() <= app.root.winfo_rootx() + app.root.winfo_width()
    assert app.text.winfo_height() >= 100
    app.close_project_btn.invoke()
    assert not app._project_open
    app.new_project_btn.invoke()
    assert app._project_open
