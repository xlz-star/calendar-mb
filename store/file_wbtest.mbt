///|
test "atomic replacement survives a reload, damaged originals are never overwritten" {
  let dir = "_build/calendar-\{@env.now()}"
  let path = dir + "/calendar.json"
  let book = Book::new()
  book.visible[1] = false
  book.appearance.mode = 1
  book.events.push({
    id: 4,
    title: "Travel",
    span: @civil.whole_days(31, 35),
    calendar: 2,
    notes: "地址\nA",
  })
  book.save(dir)
  book.twelve = true
  book.save(dir)
  let (saved, notice) = load(dir)
  assert_true(notice is None)
  assert_true(saved.twelve && !saved.visible[1] && saved.appearance.mode == 1)
  assert_true(saved.events == book.events)
  @fs.write_file(path, b"{\"version\":2}")
  let (fresh, warning) = load(dir)
  assert_true(fresh.events.is_empty() && warning is Some(_))
  assert_eq(@fs.read_file(path + ".bak"), b"{\"version\":2}")
  @fs.write_file(path, b"\xff")
  load(dir) |> ignore
  load(dir) |> ignore
  assert_eq(@fs.read_file(path + ".bak.1"), b"\xff")
  assert_false(@fs.path_exists(path + ".bak.2"))
  for ext in ["", ".bak", ".bak.1"] {
    @fs.remove_file(path + ext)
  }
  @fs.remove_dir(dir)
}

///|
test "recover readable entries, repair conflicts, skip hidden calendars" {
  let entry : Json = {
    "id": 3,
    "calendar": 0,
    "title": "Call",
    "start": "2026-03-08T10:00:00",
  }
  let raw : Json = {
    "version": 1,
    "events": [entry, entry, Json::null()],
    "settings": {
      "time_format": "12h",
      "appearance": { "accent": "Blue", "neutral": "Warm" },
    },
  }
  let b = decode(raw).unwrap()
  assert_true(b.twelve && b.appearance.neutral == 2)
  assert_true(b.appearance.conflict(0, b.appearance.swatches[0]) is None)
  assert_eq(b.events.length(), 2)
  assert_true(b.events[0].id != b.events[1].id)
  let now = b.events[0].span.start.plus(-10)
  assert_eq(b.next_up(now).unwrap().span.end.minute, 615)
  b.visible[0] = false
  assert_true(b.next_up(now) is None)
}
