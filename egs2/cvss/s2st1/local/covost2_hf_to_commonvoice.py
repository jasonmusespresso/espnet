#!/usr/bin/env python3

# Copyright 2026 Jiajun Bao
#  Apache 2.0  (http://www.apache.org/licenses/LICENSE-2.0)

"""Rebuild the Common Voice 4.0 source side of CVSS from CoVoST 2 on the HF Hub.

Common Voice 4.0 is no longer distributed by Mozilla, but the fixie-ai/covost2 dataset
keeps the original Common Voice MP3 files of the CoVoST 2 splits (and their clip names)
in parquet files. This script downloads the X->En configuration of one language and
writes the layout that local/cv_data_prep.pl reads: clips/*.mp3 and the train, dev,
test and validated tsv files. validated.tsv holds the clips of the three CoVoST 2
splits, which include every clip that CVSS uses.
"""

import argparse
import logging
import shutil
from pathlib import Path

import pyarrow.parquet as pq
from huggingface_hub import snapshot_download

REPO_ID = "fixie-ai/covost2"
# Common Voice locale names of the CVSS source languages that differ from them.
LOCALES = {"sv": "sv-SE", "zh": "zh-CN"}
SPLITS = {"train": "train", "validation": "dev", "test": "test"}
HEADER = [
    "client_id",
    "path",
    "sentence",
    "up_votes",
    "down_votes",
    "age",
    "gender",
    "accent",
]


def write_tsv(path: Path, rows: list):
    """Write rows in the tab-separated format of the Common Voice releases."""
    with path.open("w", encoding="utf-8") as f:
        for row in [HEADER] + rows:
            f.write("\t".join(row) + "\n")


def convert_split(files: list, clips: Path) -> tuple:
    """Write the clips of one split, and return its tsv rows and empty clip count."""
    rows, num_empty = [], 0
    for path in files:
        parquet = pq.ParquetFile(path)
        for i in range(parquet.num_row_groups):
            table = parquet.read_row_group(
                i, columns=["client_id", "audio", "sentence", "id"]
            )
            for client_id, audio, sentence, utt_id in zip(
                *(table.column(c).to_pylist() for c in table.column_names)
            ):
                name = f"{utt_id}.mp3"
                # A few clips are empty, as in the Common Voice release;
                # local/cv_data_prep.pl skips them.
                data = (audio or {}).get("bytes") or b""
                num_empty += not data
                (clips / name).write_bytes(data)
                rows.append([client_id, name, sentence, "", "", "", "", ""])
    return rows, num_empty


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--src_lang", required=True, help="e.g., es, fr or zh")
    parser.add_argument(
        "--dest",
        type=Path,
        required=True,
        help="Common Voice directory of the language to write",
    )
    parser.add_argument(
        "--download_dir",
        type=Path,
        default=None,
        help="Where to download the parquet files (default: <dest>/covost2_hf); "
        "it is removed after the conversion unless --keep_download is given",
    )
    parser.add_argument("--keep_download", action="store_true")
    args = parser.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(levelname)s: %(message)s")

    config = f"{LOCALES.get(args.src_lang, args.src_lang)}_en"
    download_dir = args.download_dir or args.dest / "covost2_hf"
    logging.info(f"Downloading {config} of {REPO_ID} to {download_dir}")
    snapshot_download(
        REPO_ID,
        repo_type="dataset",
        allow_patterns=[f"{config}/*"],
        local_dir=download_dir,
    )

    clips = args.dest / "clips"
    clips.mkdir(parents=True, exist_ok=True)
    all_rows = []
    for hf_split, split in SPLITS.items():
        files = sorted((download_dir / config).glob(f"{hf_split}-*.parquet"))
        if not files:
            raise FileNotFoundError(f"No {hf_split} parquet files in {download_dir}")
        rows, num_empty = convert_split(files, clips)
        write_tsv(args.dest / f"{split}.tsv", rows)
        logging.info(f"{split}: {len(rows)} clips ({num_empty} empty)")
        all_rows += rows
    write_tsv(args.dest / "validated.tsv", all_rows)
    if not args.keep_download:
        shutil.rmtree(download_dir)


if __name__ == "__main__":
    main()
