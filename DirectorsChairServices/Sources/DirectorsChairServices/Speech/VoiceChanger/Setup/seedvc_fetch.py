#!/usr/bin/env python3
# seedvc_fetch.py: fetches the weights of Seed-VC's 44.1 kHz voice model.
#
# Directors Chair runs this once, with Seed-VC's own Python and from the
# Seed-VC folder, when it downloads the voice changer. Seed-VC fetches its
# weights itself the first time it changes a voice; this makes the same
# calls, one file at a time, so that the app can show how far it is and can
# check each file before anything runs. The files go where Seed-VC looks
# for them: ./checkpoints, and ./checkpoints/hf_cache for the two models
# it loads through other libraries.
#
# This file imports Seed-VC (https://github.com/Plachtaa/seed-vc), which is
# free software under the GNU General Public License, version 3. It is
# therefore distributed under the same licence:
#
# This program is free software: you can redistribute it and/or modify it
# under the terms of the GNU General Public License as published by the
# Free Software Foundation, version 3.
#
# This program is distributed in the hope that it will be useful, but
# WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General
# Public License for more details.
#
# You should have received a copy of the GNU General Public License along
# with this program. If not, see <https://www.gnu.org/licenses/>.
#
# It prints one line of JSON for each step:
#   {"event": "file", "repository": "...", "file": "...", "state": "start"}
#   {"event": "file", "repository": "...", "file": "...", "state": "done", "path": "..."}
#   {"event": "done", "files": 9}
#   {"event": "failed", "error": "..."}

import json
import os
import sys
import traceback

# Where Seed-VC's inference.py tells the other libraries to keep their files.
os.environ["HF_HUB_CACHE"] = "./checkpoints/hf_cache"

# What the 44.1 kHz path loads: (repository, file, how Seed-VC fetches it).
# "seed-vc" is Seed-VC's own helper, which keeps files in ./checkpoints;
# "hub" is the Hugging Face cache that BigVGAN and Whisper load from.
WANTED = [
    ("Plachta/Seed-VC", "config_dit_mel_seed_uvit_whisper_base_f0_44k.yml", "seed-vc"),
    ("Plachta/Seed-VC", "DiT_seed_v2_uvit_whisper_base_f0_44k_bigvgan_pruned_ft_ema_v2.pth", "seed-vc"),
    ("lj1995/VoiceConversionWebUI", "rmvpe.pt", "seed-vc"),
    ("funasr/campplus", "campplus_cn_common.bin", "seed-vc"),
    ("nvidia/bigvgan_v2_44khz_128band_512x", "config.json", "hub"),
    ("nvidia/bigvgan_v2_44khz_128band_512x", "bigvgan_generator.pt", "hub"),
    ("openai/whisper-small", "config.json", "hub"),
    ("openai/whisper-small", "preprocessor_config.json", "hub"),
    ("openai/whisper-small", "model.safetensors", "hub"),
]


def describe(error):
    words = "%s: %s" % (type(error).__name__, error)
    return words if len(words) <= 600 else words[:600] + "..."


def main():
    # The app reads standard output one JSON line at a time. Everything else
    # that prints goes to standard error.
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
        from hf_utils import load_custom_model_from_hf
        from huggingface_hub import hf_hub_download
    except BaseException as error:
        traceback.print_exc()
        say({"event": "failed", "error": "Seed-VC's Python environment could not be used in %s. %s" % (folder, describe(error))})
        return 1

    for repository, name, route in WANTED:
        say({"event": "file", "repository": repository, "file": name, "state": "start"})
        try:
            if route == "seed-vc":
                path = load_custom_model_from_hf(repository, name, None)
            else:
                path = hf_hub_download(repo_id=repository, filename=name)
        except KeyboardInterrupt:
            raise
        except BaseException as error:
            traceback.print_exc()
            say({"event": "failed", "repository": repository, "file": name, "error": describe(error)})
            return 1
        say({"event": "file", "repository": repository, "file": name, "state": "done", "path": os.path.abspath(path)})
    say({"event": "done", "files": len(WANTED)})
    return 0


if __name__ == "__main__":
    sys.exit(main())
