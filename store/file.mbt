///|
#borrow(src, dst)
extern "C" fn replace(src : Bytes, dst : Bytes) -> Int32 = "calendar_replace"

///|
extern "C" fn platform() -> Int32 = "calendar_config_platform"

///|
fn file_name(path : String) -> Bytes {
  let terminated = path + "\u0000"
  if platform() == 1 {
    @utf16.encode(terminated, bom=false, endianness=Little)
  } else {
    @utf8.encode(terminated)
  }
}

///|
pub fn directory() -> String? {
  let home = @env.get_env_var("HOME")
  let root = match platform() {
    1 => @env.get_env_var("APPDATA")
    2 => home.map(h => h + "/Library/Application Support")
    _ =>
      match @env.get_env_var("XDG_CONFIG_HOME") {
        Some(p) if p.has_prefix("/") => Some(p)
        _ => home.map(h => h + "/.config")
      }
  }
  root.map(r => r + "/moonbow-calendar")
}

///|
fn ensure_directory(dir : String) -> Unit raise {
  if @fs.path_exists(dir) {
    return
  }
  if dir.rev_find("/") is Some(i) && i > 0 {
    ensure_directory(dir[:i].to_owned())
  }
  @fs.create_dir(dir)
}

///|
pub fn Book::save(self : Book, dir : String) -> Unit raise {
  ensure_directory(dir)
  let path = dir + "/calendar.json"
  let tmp = path + ".\{@env.now()}.tmp"
  let file = @fs.create(tmp, allow_existing=false, permission=0o600)
  errdefer @fs.remove_file(tmp)
  {
    defer file.close()
    file.write(@utf8.encode(self.encode().stringify(indent=2)))
    file.sync()
  }
  if replace(file_name(tmp), file_name(path)) != 0 {
    fail("Could not replace calendar.json")
  }
}

///|
/// 保存可能丢失信息的修复结果前，先保留原始文件。
pub fn load(dir : String) -> (Book, String?) raise {
  let path = dir + "/calendar.json"
  if !@fs.path_exists(path) {
    return (Book::new(), None)
  }
  let raw = @fs.read_file(path)
  let json = @json.parse(@utf8.decode(raw)) catch { _ => Json::null() }
  let book = decode(json)
  if book is Some(b) && b.encode() == json {
    return (b, None)
  }
  let mut n = 0
  let mut backup = path + ".bak"
  while @fs.path_exists(backup) {
    if @fs.read_file(backup) == raw {
      break
    }
    n += 1
    backup = path + ".bak.\{n}"
  }
  if !@fs.path_exists(backup) {
    @fs.write_file(
      backup,
      raw,
      create_mode=CreateNew,
      permission=0o600,
      sync=Full,
    )
  }
  let issue = if book is None {
    "Unreadable or newer file"
  } else {
    "Recovered calendar data"
  }
  (book.unwrap_or(Book::new()), Some("\{issue}. Original saved to \{backup}"))
}
