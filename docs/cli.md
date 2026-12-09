# Command line

**English** | [ไทย](cli.th.md)

## Reports

```bash
# Full report (recommended)
python3 scripts/report/disk_report.py > full_report.txt 2>&1 && cat full_report.txt

# Individual parts
python3 scripts/report/check_system_data.py > result.txt 2>&1
python3 scripts/report/check_system_data_2.py > result.txt 2>&1
python3 scripts/report/check_android_flutter.py > result.txt 2>&1
```

## Clean scripts

```bash
bash scripts/clean/clean_flutter.sh -n ~/Projects   # dry run first, always
bash scripts/clean/clean_flutter.sh ~/Projects      # really delete
bash scripts/clean/clean_node.sh ~/Projects         # asks y/n before deleting
bash scripts/clean/clean_node.sh -y ~/Projects      # no prompt (non-interactive use)
bash scripts/clean/clean_rust.sh -n ~/Projects      # dry run: list target/ folders and sizes
bash scripts/clean/clean_rust.sh ~/Projects         # asks y/n before deleting (-y skips the prompt)
bash scripts/clean/clean_node.sh --lang th ~/Projects   # print Thai (en or th), on any of the three
```

`clean_flutter.sh` also takes `-m` (manual mode: delete build files without needing the Flutter SDK).

`clean_rust.sh` takes `-n` / `--dry-run`, `-y` / `--yes` and `-h` / `--help`. The path is optional and defaults to `~/Documents`. It only removes `target/` folders that sit next to a `Cargo.toml`.

All three scripts print English or Thai. The language is chosen in this order: `--lang en|th` or the `DISKCLEAN_LANG` environment variable, then the locale (`LC_ALL`, `LC_MESSAGES`, `LANG`; Thai if any of them asks for Thai), then English. `-h` prints its usage in the selected language. An unknown value, such as `--lang xx`, exits with status 2.

← [README](../README.md)
