///|
priv struct Draft {
  original : Event?
  id : Int32
  fields : Array[@ui.Entity[@ui.TextInput]]
  mut calendar : Int32
  mut all_day : Bool
  mut picker : Int32?
  mut shown : Int32
  mut minute : Int32
  picker_focus : @ui.FocusHandle
  mut error : String
  scroll : @ui.ScrollHandle
  times : @ui.ScrollHandle
  center : Point?
  handles : Array[@ui.Subscription]
}

///|
fn Calendar::open(
  self : Calendar,
  e : Event,
  create : Bool,
  w : Window,
  cx : Cx,
) -> Unit {
  if self.blocked {
    return
  }
  self.stop_drag()
  self.clear_toast()
  self.drawer = false
  self.mini_picker = None
  self.agenda = None
  let t = theme(self.book.appearance, w)
  let fields : Array[@ui.Entity[@ui.TextInput]] = []
  let handles : Array[@ui.Subscription] = []
  let end = if e.span.all_day { e.span.last() } else { e.span.end.day }
  let start_time = if e.span.all_day { 540 } else { e.span.start.minute }
  let end_time = if e.span.all_day { 600 } else { e.span.end.minute }
  let values = [
    e.title,
    date(e.span.start.day).to_string(),
    if legal(end) {
      date(end).to_string()
    } else {
      "10000-01-01"
    },
    self.clock(start_time),
    self.clock(end_time),
    e.notes,
  ]
  for i, s in values {
    let style : @ui.TextInputStyle = {
      ..@ui.TextInputStyle::default(),
      padding_x: 9,
      padding_y: 8,
      corner_radius: 8,
      border_color: t.line,
      focus_border_color: t.accent,
      background: t.subtle,
      text_color: Some(t.fg),
      placeholder_color: t.muted,
      caret_color: t.fg,
      selection_color: t.accent.opacity(0.25),
    }
    let placeholder = match i {
      0 => "Add a title"
      5 => "Notes"
      1 | 2 => "YYYY-MM-DD"
      _ => "Time"
    }
    let field = cx.new_entity(c => {
      @ui.TextInput::new(
        c,
        placeholder~,
        style~,
        multiline=i == 5,
        min_lines=if i == 5 { 2 } else { 1 },
        max_lines=if i == 5 { 4 } else { 1 },
      )
    })
    field.update(cx.app(), (v, c) => v.set_text(s, c))
    fields.push(field)
    handles.push(
      cx.observe(field, (a, _, c) => {
        if a.draft is Some(d) && d.error != "" {
          d.error = ""
        }
        c.notify()
      }),
    )
  }
  self.draft = Some({
    original: if create {
      None
    } else {
      Some(e)
    },
    id: e.id,
    fields,
    calendar: e.calendar,
    all_day: e.span.all_day,
    picker: None,
    shown: e.span.start.day,
    minute: start_time,
    picker_focus: cx.focus_handle().tab_stop(true),
    error: "",
    scroll: @ui.ScrollHandle::new(),
    times: @ui.ScrollHandle::new(),
    center: if w.last_input_was_keyboard() {
      None
    } else {
      w.mouse_position()
    },
    handles,
  })
  fields[0].read(cx.app()).focus_handle().focus(w)
}

///|
fn Calendar::dismiss(self : Calendar, w : Window, _cx : Cx) -> Unit {
  self.root_focus.focus(w)
  if self.draft is Some(d) {
    for sub in d.handles {
      sub.unsubscribe()
    }
    // 按钮点击后，输入框仍会处理本次鼠标松开事件。
    self.retired.append(d.fields)
    self.draft = None
  }
  self.agenda = None
}

///|
fn Draft::value(self : Draft, i : Int32, cx : Cx) -> String {
  self.fields[i].read(cx.app()).text()
}

///|
fn Draft::set(self : Draft, i : Int32, s : String, cx : Cx) -> Unit {
  self.fields[i].update(cx.app(), (v, c) => v.set_text(s, c))
}

///|
fn Draft::pick(
  self : Draft,
  i : Int32,
  value : String,
  w : Window,
  cx : Cx,
) -> Unit {
  if i == 1 && self.value(1, cx) == self.value(2, cx) {
    self.set(2, value, cx)
  }
  self.set(i, value, cx)
  self.picker = None
  self.fields[i].read(cx.app()).focus_handle().focus(w)
}

///|
fn Draft::span(self : Draft, twelve : Bool, cx : Cx) -> Result[Span, String] {
  guard @civil.parse_date(self.value(1, cx).trim()) is Some(start_day) else {
    return Err("Enter a valid start date as YYYY-MM-DD.")
  }
  let last = self.value(2, cx).trim()
  let end_day = if !self.all_day && last == "10000-01-01" {
    @civil.LastDay + 1
  } else {
    guard @civil.parse_date(last) is Some(d) else {
      return Err("Enter a valid end date as YYYY-MM-DD.")
    }
    d
  }
  if self.all_day {
    guard end_day >= start_day else {
      return Err("The last day must be on or after the first.")
    }
    return Ok(@civil.whole_days(start_day, end_day))
  }
  let example = if twelve { "2:30 PM" } else { "14:30" }
  guard @civil.parse_time(self.value(3, cx), twelve~) is Some(lo) else {
    return Err("Enter a start time like \{example}.")
  }
  guard @civil.parse_time(self.value(4, cx), twelve~) is Some(hi) else {
    return Err("Enter an end time like \{example}.")
  }
  let span : Span = {
    start: { day: start_day, minute: lo, },
    end: { day: end_day, minute: hi, },
    all_day: false,
  }
  if span.valid() {
    Ok(span)
  } else {
    Err("The end must be after the start.")
  }
}

///|
fn Calendar::submit(self : Calendar, w : Window, cx : Cx) -> Unit {
  guard self.draft is Some(d) else { return }
  let title = d.value(0, cx).trim().to_owned()
  if title.is_empty() {
    d.error = "Enter a title."
    d.fields[0].read(cx.app()).focus_handle().focus(w)
    return
  }
  let span = match d.span(self.book.twelve, cx) {
    Ok(span) => span
    Err(err) => {
      d.error = err
      return
    }
  }
  let event : Event = {
    id: d.id,
    title,
    calendar: d.calendar,
    span,
    notes: d.value(5, cx),
  }
  self.book.visible[d.calendar] = true
  self.edit(d.original, Some(event))
  self.dismiss(w, cx)
  if !span.touches(self.day) {
    self.jump(span.start.day)
  }
  self.cursor = Some(event.id)
}

///|
fn Calendar::delete_event(self : Calendar, w : Window, cx : Cx) -> Unit {
  guard self.draft is Some(d) && d.original is Some(e) else { return }
  self.edit(Some(e), None)
  self.dismiss(w, cx)
  self.toast = Some(
    cx.after(8000, (a, c) => {
      a.toast = None
      c.notify()
    }),
  )
}

///|
fn Calendar::picker(
  self : Calendar,
  u : Ui,
  d : Draft,
  i : Int32,
  width : Float,
) -> Div {
  let t = u.t
  let panel = div().flex_col().w(width).gap(10).track_focus(d.picker_focus)
  let close = u
    .button("picker-back", (_, w, c) => {
      d.picker = None
      d.fields[i].read(c.app()).focus_handle().focus(w)
    })
    .size(32)
    .child(icon(ChevronLeft, t.fg))
  let title = if i < 3 {
    "\{month_name(d.shown)} \{date(d.shown).year()}"
  } else if i == 3 {
    "Start time"
  } else {
    "End time"
  }
  let head = row()
    .flex_none()
    .gap(6)
    .child(close)
    .child(label(title, 15, t.fg, weight=650).flex_1())
  if i < 3 {
    for delta in [-1, 1] {
      head.child(
        u
        .button("field-nav\{delta}", (_, _, _) => {
          d.shown = @civil.shift(d.shown, delta)
        })
        .size(28)
        .child(icon(if delta < 0 { ChevronLeft } else { ChevronRight }, t.text)),
      )
      |> ignore
    }
    panel
    .child(head)
    .child(self.mini_grid(u, Field(i), d.shown, d.shown, width, 34))
  } else {
    let list = div().h(272).flex_col().overflow_y_scroll(d.times)
    for j in 0..<96 {
      let s = self.clock(j * 15)
      let b = u
        .button("slot-\{j}", (_, w, c) => d.pick(i, s, w, c), tab=false)
        .h(34)
        .px(12)
        .justify_between()
        .child(label(s, 13, t.fg))
      if j * 15 == d.minute {
        b.bg(t.page).child(icon(Check, t.accent)) |> ignore
      }
      list.child(b) |> ignore
    }
    panel.child(head).child(list)
  }
}

///|
fn Calendar::editor(self : Calendar, u : Ui, d : Draft, width : Float) -> Div {
  let t = u.t
  if d.picker is Some(i) {
    return self.picker(u, d, i, width)
  }
  let panel = div().w(width).flex_col().gap(10)
  panel.child(
    row()
    .gap(7)
    .child(mark(d.calendar, t.calendars[d.calendar].dot, size=9))
    .child(
      label(
        if d.original is None {
          "New event"
        } else {
          "Edit event"
        },
        17,
        t.fg,
        weight=650,
      ).flex_1(),
    )
    .child(
      u
      .button("close-editor", (a, w, c) => a.dismiss(w, c))
      .size(28)
      .child(icon(X, t.muted)),
    ),
  )
  |> ignore
  panel.child(div().w_full().text_size(16).child(d.fields[0])) |> ignore
  let calendars = row().gap(5).flex_wrap()
  for i, title in @store.names {
    let ink = t.calendars[i]
    let b = u
      .button("event-cal\{i}", (_, _, _) => d.calendar = i)
      .gap(5)
      .px(7)
      .h(28)
      .child(mark(i, ink.dot))
      .child(label(title, 11, ink.label, weight=550))
      .bg(ink.fill)
    if i == d.calendar {
      b.border(1.5).border_color(ink.dot) |> ignore
    }
    calendars.child(b) |> ignore
  }
  panel.child(calendars) |> ignore
  let box = center().size(16).border(1).rounded(5).border_color(t.muted)
  if d.all_day {
    box.bg(t.accent).border_color(t.accent).child(icon(Check, white, size=12))
    |> ignore
  }
  panel.child(
    u
    .button("all-day", (_, _, c) => {
      d.all_day = !d.all_day
      if !d.all_day {
        for i in [3, 4] {
          if @civil.parse_time(d.value(i, c)) is None {
            d.set(i, self.clock((i + 6) * 60), c)
          }
        }
      }
    })
    .justify_start()
    .gap(7)
    .h(26)
    .child(box)
    .child(label("All day", 13, t.text)),
  )
  |> ignore
  for i in 1..<=2 {
    let line = row().gap(5).flex_wrap()
    line.child(label(if i == 1 { "Starts" } else { "Ends" }, 12, t.muted).w(42))
    |> ignore
    for k in [i, i + 2] {
      if k > 2 && d.all_day {
        continue
      }
      let b = u
        .button("pick-\{k}", (a, w, c) => {
          d.picker = Some(k)
          d.shown = @civil.parse_date(d.value(i, c).trim()).unwrap_or(a.day)
          if k > 2 {
            let minute = @civil.parse_time(d.value(k, c)).unwrap_or(540)
            d.minute = minute / 15 * 15
            d.times.scroll_to(f((minute / 15 - 3).max(0)) * 34)
          }
          d.picker_focus.focus(w)
        })
        .size(24)
        .child(icon(if k < 3 { ChevronDown } else { Clock }, t.muted, size=14))
      line.child(
        row()
        .gap(1)
        .flex_1()
        .min_w(if k < 3 { 130 } else if self.book.twelve { 114 } else { 92 })
        .child(div().flex_1().min_w(0).text_size(13).child(d.fields[k]))
        .child(b),
      )
      |> ignore
    }
    panel.child(line) |> ignore
  }
  let summary = match d.span(self.book.twelve, u.cx) {
    Err(err) => err
    Ok(span) => {
      let days = span.last() - span.start.day + 1
      let duration = (span.end.day.to_int64() - span.start.day.to_int64()) *
        1440L +
        span.end.minute.to_int64() -
        span.start.minute.to_int64()
      let length = if span.all_day {
        if days == 1 {
          "All day"
        } else {
          "\{days} days"
        }
      } else if duration < 60 {
        "\{duration} min"
      } else if duration % 60L == 0 {
        "\{duration/60L} h"
      } else {
        "\{duration/60L} h \{duration%60L} min"
      }
      "\{@store.weekdays[@civil.weekday(span.start.day)]}, \{compact_date(span.start.day)} · \{length}"
    }
  }
  panel
  .child(div().bg(t.page).rounded(7).p(9).child(label(summary, 12, t.text)))
  .child(div().text_size(13).w_full().child(d.fields[5]))
  |> ignore
  if d.error != "" {
    panel.child(label(d.error, 12, t.accent)) |> ignore
  }
  let footer = row().gap(8).flex_wrap()
  if d.original is Some(_) {
    footer.child(
      u
      .button("delete", (a, w, c) => a.delete_event(w, c))
      .size(34)
      .child(icon(Trash, t.accent)),
    )
    |> ignore
  }
  footer
  .child(div().flex_1())
  .child(
    u
    .button("cancel", (a, w, c) => a.dismiss(w, c))
    .px(12)
    .h(34)
    .child(label("Cancel", 13, t.text)),
  )
  .child(
    u
    .button("save", (a, w, c) => a.submit(w, c))
    .h(34)
    .px(18)
    .bg(t.accent)
    .hover(z => z.bg(t.accent.opacity(0.85)))
    .child(label("Save", 13, white, weight=600)),
  )
  |> ignore
  panel.child(footer)
}
