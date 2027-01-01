# seedvc_worker.py
#
# A job runner for Seed-VC (https://github.com/Plachtaa/seed-vc), started by
# Directors Chair as a separate program. Directors Chair runs it with the
# Python of a Seed-VC folder, in that folder, and talks to it over its
# standard input and output only: one line of JSON for each job, one line
# of JSON for each answer. The models are loaded for the first job and
# kept for the ones after it, so a film's takes do not each pay for
# loading them again.
#
# Copyright (C) 2026 the Directors Chair authors
#
# This program imports and calls Seed-VC's inference.py, which is licensed
# under the GNU General Public License, version 3. This program is free
# software: you can redistribute it and/or modify it under the terms of the
# GNU General Public License as published by the Free Software Foundation,
# version 3.
#
# This program is distributed in the hope that it will be useful, but
# WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General
# Public License for more details.
#
# You should have received a copy of the GNU General Public License along
# with this program. If not, see <https://www.gnu.org/licenses/>.
#
# A job:     {"id": "...", "source": "/a/take.wav", "reference": "/a/voice.wav",
#             "output": "/a/folder", "diffusion_steps": 30, "length_adjust": 1.0,
#             "inference_cfg_rate": 0.7, "f0_condition": true,
#             "auto_f0_adjust": true, "semi_tone_shift": 0, "fp16": true}
# An answer: {"id": "...", "ok": true, "file": "/a/folder/vc_....wav",
#             "seconds": 14.2, "loaded_models": true}
#        or: {"id": "...", "ok": false, "error": "..."}
# At start:  {"event": "ready", "device": "mps", "python": "3.10.22"}
#        or: {"event": "failed", "error": "..."}
# To end:    {"quit": true}, or close its standard input.

import argparse
import glob
import json
import os
import sys
import time
import traceback


def describe(error):
    words = "%s: %s" % (type(error).__name__, error)
    return words if len(words) <= 600 else words[:600] + "..."


def run(inference, job, loads):
    """Changes one take and says where the result is."""
    identifier = job.get("id", "")
    started = time.time()
    try:
        source = job["source"]
        reference = job["reference"]
        output = job["output"]
        for path in (source, reference):
            if not os.path.isfile(path):
                raise FileNotFoundError("there is no file at %s" % path)
        before = loads[0]
        args = argparse.Namespace(
            source=source,
            target=reference,
            output=output,
            diffusion_steps=int(job.get("diffusion_steps", 30)),
            length_adjust=float(job.get("length_adjust", 1.0)),
            inference_cfg_rate=float(job.get("inference_cfg_rate", 0.7)),
            f0_condition=bool(job.get("f0_condition", True)),
            auto_f0_adjust=bool(job.get("auto_f0_adjust", True)),
            semi_tone_shift=int(job.get("semi_tone_shift", 0)),
            checkpoint=job.get("checkpoint"),
            config=job.get("config"),
            fp16=bool(job.get("fp16", True)),
        )
        inference.main(args)
        # inference.py names its file from the two inputs and three settings.
        name = "vc_%s_%s_%s_%s_%s.wav" % (
            os.path.basename(source).split(".")[0],
            os.path.basename(reference).split(".")[0],
            args.length_adjust,
            args.diffusion_steps,
            args.inference_cfg_rate,
        )
        made = os.path.join(output, name)
        if not os.path.isfile(made):
            newer = [path for path in glob.glob(os.path.join(output, "vc_*.wav"))
                     if os.path.getmtime(path) >= started - 1]
            if not newer:
                raise RuntimeError("Seed-VC finished without writing a file")
            made = max(newer, key=os.path.getmtime)
        return {"id": identifier, "ok": True, "file": made,
                "seconds": round(time.time() - started, 3), "loaded_models": loads[0] > before}
    except KeyboardInterrupt:
        raise
    except BaseException as error:  # a failed take must not end the worker
        traceback.print_exc()
        return {"id": identifier, "ok": False, "error": describe(error),
                "seconds": round(time.time() - started, 3)}


def main():
    # The app reads standard output one JSON line at a time. Everything else
    # that prints (Seed-VC, PyTorch, progress bars) goes to standard error.
    answers = os.fdopen(os.dup(1), "w", encoding="utf-8")
    os.dup2(2, 1)
    sys.stdout = sys.stderr

    def say(message):
        answers.write(json.dumps(message) + "\n")
        answers.flush()

    folder = os.getcwd()
    if folder not in sys.path:
        sys.path.insert(0, folder)
    try:
        import inference
    except BaseException as error:
        traceback.print_exc()
        say({"event": "failed", "error": "Seed-VC could not be loaded in %s. %s" % (folder, describe(error))})
        return 1

    # The models are loaded once and kept: inference.main asks for them on
    # every take, and is handed the same ones while the settings that choose
    # the model do not change.
    loaded = {}
    loads = [0]
    load_models = inference.load_models

    def load_once(args):
        key = (bool(args.f0_condition), args.checkpoint, args.config, bool(args.fp16))
        if key not in loaded:
            loaded.clear()  # one set of models in memory at a time
            loaded[key] = load_models(args)
            loads[0] += 1
        return loaded[key]

    inference.load_models = load_once

    say({"event": "ready", "device": str(getattr(inference, "device", "")),
         "python": sys.version.split()[0]})

    while True:
        line = sys.stdin.readline()
        if not line:
            break  # the app closed the pipe, or is gone
        line = line.strip()
        if not line:
            continue
        try:
            job = json.loads(line)
        except ValueError:
            say({"id": "", "ok": False, "error": "a job that is not JSON was sent"})
            continue
        if job.get("quit"):
            break
        say(run(inference, job, loads))
    return 0


if __name__ == "__main__":
    sys.exit(main())
