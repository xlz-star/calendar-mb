///|
priv struct Session {
  app : @ui.App
  w : Window
  root : @ui.Entity[Calendar]
  mut width : Int32
  mut height : Int32
}

///|
fn session(dir? : String) -> Session {
  let app = @ui.App::new()
  app.text_system().load_system_fonts() |> ignore
  let w = Window::new(app)
  let now : Stamp = {
    day: @civil.parse_date("2026-10-28").unwrap(),
    minute: 580,
  }
  let root = app.new_entity(cx => {
    let a = Calendar::new(now, dir, cx)
    if dir is Some(_) {
      a.load()
    }
    a
  })
  w.set_root(root)
  let s : Session = { app, w, root, width: 1280, height: 820, }
  s.draw()
  s
}

///|
fn Session::draw(self : Session) -> Unit {
  self.w.render_root(f(self.width), f(self.height), 1) |> ignore
}

///|
fn Session::key(self : Session, key : String) -> Unit {
  self.w.dispatch_key_down({
    keystroke: @ui.Keystroke::parse(key),
    is_held: false,
  })
  |> ignore
  self.draw()
}

///|
fn Session::drag(
  self : Session,
  from : Point,
  to : Point,
  cancel~ : Bool = false,
) -> Unit {
  let mods = @ui.Modifiers::none()
  self.w.dispatch_mouse_event(
    Down({ button: Left, position: from, modifiers: mods, }),
  )
  self.w.dispatch_mouse_event(Move({ position: to, modifiers: mods, }))
  self.draw()
  if cancel {
    self.key("escape")
  }
  self.w.dispatch_mouse_event(
    Up({ button: Left, position: to, modifiers: mods, }),
  )
  self.draw()
}

///|
fn Session::click(self : Session, x : Float, y : Float) -> Unit {
  self.drag({ x, y, }, { x, y, })
}

///|
fn Session::shot(self : Session, name : String) -> Unit raise {
  if @env.get_env_var("CALENDAR_SHOTS") != Some("1") {
    return
  }
  let pixels = @gpu.render_offscreen(
    self.w.scene(),
    self.w.atlas(),
    background,
    self.width.reinterpret_as_uint(),
    self.height.reinterpret_as_uint(),
  )
  @fs.write_file("_build/\{name}-\{self.width}x\{self.height}.rgba", pixels)
}

///|
test "week drag, move, resize, cancel and undo through pointer dispatch" {
  let s = session()
  let a = s.root.read(s.app)
  s.key("w")
  assert_true(a.view == Week)
  let g = a.grid.unwrap()
  let at = (col : Int32, minute : Int32) => Point::{
    x: g.x + g.column() * (f(col) + 0.4),
    y: g.y + g.all_h + f(minute) * Hour / 60 - g.offset,
  }
  s.drag(at(2, 600), at(2, 660))
  assert_eq(a.book.events.length(), 1)
  assert_true(a.book.events[0].span.segment(a.day) == Some((600, 660)))
  s.drag(at(2, 620), at(3, 665))
  assert_true(a.book.events[0].span.segment(a.day + 1) == Some((645, 705)))
  s.drag(at(3, 701), at(3, 735))
  assert_true(a.book.events[0].span.segment(a.day + 1) == Some((645, 735)))
  s.drag(at(3, 665), at(4, 720), cancel=true)
  assert_true(a.book.events[0].span.segment(a.day + 1) == Some((645, 735)))
  s.key("cmd-z")
  assert_true(a.book.events[0].span.segment(a.day + 1) == Some((645, 705)))
  s.key("cmd-shift-z")
  assert_true(a.book.events[0].span.segment(a.day + 1) == Some((645, 735)))
  s.drag(at(3, 660), { x: at(3, 660).x, y: g.y + 10, })
  assert_true(a.book.events[0].span == @civil.whole_days(a.day + 1, a.day + 1))
  let target = a.day + 2
  s.click(g.x + g.column() * 4.5, g.y - 18)
  assert_true(a.view == Day)
  assert_eq(a.day, target)
}

///|
test "month gestures cross week edges, edit by click and cancel without saving" {
  let s = session()
  let a = s.root.read(s.app)
  let g = a.grid.unwrap()
  let at = (i : Int32) => Point::{
    x: g.x + g.column() * (f(i % 7) + 0.5),
    y: g.y + g.row_h * f(i / 7) + 40,
  }
  s.drag(at(5), at(9))
  assert_true(
    a.book.events[0].span == @civil.whole_days(g.first + 5, g.first + 9),
  )
  s.drag(at(8), at(15))
  assert_true(
    a.book.events[0].span == @civil.whole_days(g.first + 12, g.first + 16),
  )
  s.click(at(15).x, at(15).y)
  assert_true(a.draft is Some(_))
  s.w.dispatch_ime_commit("Changed")
  s.key("escape")
  assert_true(a.draft is None)
  assert_eq(a.book.events[0].title, "New event")
  s.w.dispatch_mouse_event(
    ScrollWheel({
      position: at(10),
      delta_x: 0,
      delta_y: -g.row_h * 5,
      modifiers: @ui.Modifiers::none(),
      precise: true,
      touch_phase: Moved,
    }),
  )
  s.draw()
  assert_eq(date(a.day).month(), 11)
}

///|
test "keyboard creation, title IME, view navigation, small screen and color controls" {
  let s = session()
  let a = s.root.read(s.app)
  s.shot("empty")
  s.key("n")
  s.key("d")
  assert_true(a.view == Month)
  s.w.dispatch_ime_commit("Design review")
  s.key("enter")
  assert_eq(a.book.events.length(), 1)
  assert_eq(a.book.events[0].title, "Design review")
  let today = a.day
  let add = (
    name : String,
    calendar : Int32,
    delta : Int32,
    start : Int32,
    duration : Int32,
  ) => {
    let at : Stamp = { day: today + delta, minute: start, }
    let span = if duration < 0 {
      @civil.whole_days(at.day, at.day - duration - 1)
    } else {
      Span::{ start: at, end: at.plus(duration), all_day: false, }
    }
    a.book.events.push({
      title: name,
      calendar,
      id: a.book.next_id(),
      span,
      notes: "",
    })
  }
  add("Planning", 0, -2, 540, 60)
  add("Team offsite", 0, -13, 0, -3)
  add("Book club", 1, -7, 1080, 120)
  add("Architecture", 0, -1, 610, 75)
  add("Release", 2, 0, 630, 120)
  add("Yoga", 1, 0, 840, 60)
  add("Studio time", 2, -19, 900, 60)
  add("Hiking", 1, 3, 0, -2)
  add("Birthday", 1, -10, 0, -1)
  add("Train tickets", 1, 1, 700, 60)
  add("Research", 2, 2, 900, 90)
  s.key("t")
  s.shot("month")
  s.click(110, 535)
  assert_true(a.mini_picker is Some(_))
  s.shot("month-picker")
  s.key("up")
  s.key("enter")
  assert_eq(date(a.day).month(), 7)
  s.key("t")
  s.key("d")
  assert_true(a.view == Day)
  s.shot("day")
  s.key("w")
  s.shot("week")
  s.key("y")
  assert_true(a.view == Year)
  s.shot("year")
  s.key("m")
  s.click(98, 772)
  assert_true(a.settings)
  s.shot("appearance")
  s.click(1080, 348)
  assert_eq(a.book.appearance.swatches[1], 6)
  s.click(1030, 148)
  assert_eq(a.book.appearance.mode, 1)
  s.shot("appearance-dark")
  s.key("escape")
  s.key("t")
  s.shot("dark")
  s.key("n")
  s.shot("editor")
  s.key("escape")
  s.width = 390
  s.height = 736
  s.draw()
  s.shot("narrow")
  s.click(28, 30)
  assert_true(a.drawer)
  s.shot("sidebar")
  s.key("escape")
  s.key("w")
  s.shot("narrow-week")
  s.key("n")
  s.shot("narrow-editor")
}

///|
test "event picker controls, all-day dates, deletion, and undo" {
  let s = session()
  let a = s.root.read(s.app)
  s.key("n")
  s.w.dispatch_ime_commit("Workshop")
  s.draw()
  s.shot("new-event")
  let d = a.draft.unwrap()
  s.click(552, 260)
  assert_eq(d.calendar, 1)
  s.click(809, 336)
  assert_true(d.picker == Some(3))
  s.shot("time-picker")
  s.click(520, 260)
  assert_true(d.picker is None)
  s.click(649, 336)
  assert_true(d.picker == Some(1))
  s.shot("date-picker")
  s.key("escape")
  s.click(479, 295)
  assert_true(d.all_day)
  s.click(788, 536)
  assert_true(a.draft is None)
  assert_eq(a.book.events.length(), 1)
  assert_true(a.book.events[0].span == @civil.whole_days(a.day, a.day))
  let g = a.grid.unwrap()
  let hit = g.hits.iter().find_first(h => h.target is Block(_, _)).unwrap()
  s.click(g.x + hit.x + 10, g.y + hit.y + 10)
  assert_true(a.draft is Some(_))
  s.shot("edit-event")
  s.key("shift-tab")
  s.click(604, 669)
  assert_true(a.draft is None)
  assert_true(a.toast is Some(_))
  assert_true(a.book.events.is_empty())
  s.click(707, 775)
  assert_eq(a.book.events[0].title, "Workshop")
}

///|
test "event picker arrows select time and date across a month boundary" {
  let s = session()
  let a = s.root.read(s.app)
  s.key("n")
  s.w.dispatch_ime_commit("Trip")
  s.click(809, 336)
  s.key("down")
  s.key("enter")
  let draft = a.draft.unwrap()
  assert_eq(draft.fields[3].read(s.app).text(), "10:15")
  s.click(649, 336)
  s.key("end")
  s.key("right")
  s.key("enter")
  assert_eq(draft.fields[1].read(s.app).text(), "2026-11-01")
  assert_eq(draft.fields[2].read(s.app).text(), "2026-11-01")
  s.key("enter")
  assert_eq(a.book.events.length(), 1)
  assert_eq(a.book.events[0].span.start.minute, 615)
  assert_eq(a.day, @civil.parse_date("2026-11-01").unwrap())
}

///|
test "overflow opens that day's agenda and hidden calendars disable creation" {
  let s = session()
  let a = s.root.read(s.app)
  for i in 0..<7 {
    a.book.events.push({
      title: "Visit \{i}",
      calendar: 0,
      id: i + 1,
      span: @civil.whole_days(a.day, a.day),
      notes: "",
    })
  }
  s.key("t")
  let g = a.grid.unwrap()
  let more = g.hits.iter().find_first(h => h.target is More(_)).unwrap()
  s.click(g.x + more.x + 8, g.y + more.y + 7)
  assert_true(a.agenda is Some((day, _)) && day == a.day)
  s.shot("agenda")
  s.key("escape")
  for i in 0..<3 {
    s.click(40, 112 + 36 * f(i))
  }
  assert_eq(a.book.visible, [false, false, false])
  s.key("n")
  assert_true(a.draft is None)
  assert_true(a.notice.has_prefix("Turn on"))
}

///|
test "event, visibility, time format and appearance survive a full session reload" {
  let dir = "_build/relaunch-\{@env.now()}"
  let s = session(dir~)
  s.key("n")
  s.w.dispatch_ime_commit("产品评审")
  s.key("enter")
  s.click(40, 254)
  s.click(98, 772)
  s.click(1080, 348)
  s.click(1030, 148)
  s.click(1094, 624)
  let reopened = session(dir~)
  let a = reopened.root.read(reopened.app)
  assert_eq(a.notice, "")
  assert_eq(a.book.events.length(), 1)
  assert_eq(a.book.events[0].title, "产品评审")
  assert_eq(a.book.appearance.swatches[1], 6)
  assert_eq(a.book.appearance.mode, 1)
  assert_true(a.book.twelve)
  assert_false(a.book.visible[0])
  assert_true(a.book.next_up(a.now) is None)
  @fs.remove_file(dir + "/calendar.json")
  @fs.remove_dir(dir)
}

///|
test "scrolling within the first week keeps a month beginning on Sunday" {
  let s = session()
  let a = s.root.read(s.app)
  s.key("right")
  let november = @civil.parse_date("2026-11-28").unwrap()
  assert_eq(a.day, november)
  let g = a.grid.unwrap()
  a.scroll_grid(1) |> ignore
  assert_eq(a.day, november)
  a.scroll_grid(-g.row_h) |> ignore
  assert_eq(a.day, november - 31)
  a.scroll_grid(g.row_h) |> ignore
  assert_eq(a.day, november)
}

///|
test "midnight segments and overshooting the bottom during a resize" {
  let s = session()
  let a = s.root.read(s.app)
  s.key("d")
  let start : Stamp = { day: a.day, minute: 1350, }
  let span : Span = { start, end: start.plus(120), all_day: false, }
  assert_eq(a.segment_label(span, a.day), "22:30 – 24:00")
  assert_eq(a.segment_label(span, a.day + 1), "00:00 – 00:30")
  a.book.twelve = true
  assert_eq(a.segment_label(span, a.day), "10:30 PM – 12:00 AM next day")
  a.book.events.push({
    title: "Call",
    calendar: 1,
    id: 1,
    span: { ..span, end: start.plus(45), },
    notes: "",
  })
  a.time_y = 24 * Hour
  s.key("escape")
  let g = a.grid.unwrap()
  let grip = g.hits.iter().find_first(h => h.target is Block(_, true)).unwrap()
  s.drag({ x: g.x + grip.x + 12, y: g.y + grip.y + 3, }, {
    x: g.x + 24,
    y: g.y + g.h + 9,
  })
  assert_eq(a.book.events[0].span.end.minute, 0)
  assert_eq(a.book.events[0].span.end.day, a.day + 1)
}

///|
test "year arrows reach month headings without moving the date before activation" {
  let s = session()
  let a = s.root.read(s.app)
  s.key("y")
  a.grid_focus.focus(s.w)
  s.key("home")
  assert_eq(date(a.year_stop.unwrap().day).day(), 26)
  s.key("end")
  assert_eq(date(a.year_stop.unwrap().day).day(), 31)
  for _ in 0..<5 {
    s.key("up")
  }
  assert_true(a.year_stop.unwrap().title)
  s.key("right")
  assert_eq(a.day, a.now.day)
  s.key("enter")
  assert_true(a.view == Month)
  assert_eq(date(a.day).to_string(), "2026-11-01")
}

///|
test "midnight follows today across New Year while preserving an independently browsed month" {
  let s = session()
  let a = s.root.read(s.app)
  let day = @civil.parse_date("2026-12-31").unwrap()
  a.update_clock({ day, minute: 1439, })
  let other = @civil.shift(day, -2)
  a.mini = other
  a.update_clock({ day: day + 1, minute: 0, })
  assert_eq(a.day, day + 1)
  assert_eq(a.wanted, 1)
  assert_eq(a.mini, other)
  assert_eq(a.week_top, @civil.week(day + 1, 0))
  a.jump(other)
  a.update_clock({ day: day + 2, minute: 0, })
  assert_eq(a.day, other)
}
