# ลบทุก Rust project ในเครื่องพร้อมกัน
find ~/Documents -name "target" -type d -maxdepth 6 | \
  xargs -I{} sh -c 'test -f "$(dirname {})/Cargo.toml" && rm -rf "{}"'