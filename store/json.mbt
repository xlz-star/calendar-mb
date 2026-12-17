///|
fn Event::encode(self : Event) -> Json {
  {
    "id": self.id,
    "title": self.title,
    "calendar": self.calendar,
    "start": self.span.start.iso(),
    "end": self.span.end.iso(),
    "all_day": self.span.all_day,
    "notes": self.notes,
  }
}

///|
fn Book::encode(self : Book) -> Json {
  let a = self.appearance
  let c = a.swatches
  let calendars : Array[Json] = []
  for id, visible in self.visible {
    calendars.push({ "id": id, "visible": visible })
  }
  let time = if self.twelve { "12h" } else { "24h" }
  {
    "version": 1,
    "calendars": calendars,
    "events": self.events.map(e => e.encode()),
    "settings": {
      "week_start": weekdays[self.first],
      "time_format": time,
      "appearance": {
        "mode": modes[a.mode],
        "neutral": neutrals[a.neutral],
        "accent": accents[c[0]],
        "calendar_colors": {
          "work": colors[c[1]],
          "personal": colors[c[2]],
          "side": colors[c[3]],
        },
      },
    },
  }
}

///|
fn get(obj : Json, key : String) -> Json {
  if obj is Object(o) {
    o.get(key).unwrap_or(Json::null())
  } else {
    Json::null()
  }
}

///|
fn text(obj : Json, key : String) -> String {
  if get(obj, key) is String(s) {
    s
  } else {
    ""
  }
}

///|
fn index(
  obj : Json,
  key : String,
  values : Array[String],
  fallback : Int32,
) -> Int32 {
  let name = text(obj, key)
  values.search_by(v => v == name).unwrap_or(fallback)
}

///|
fn id_of(obj : Json, key : String) -> Int32? {
  let id : Int32 = @json.from_json(get(obj, key)) catch { _ => return None }
  if id >= 0 {
    Some(id)
  } else {
    None
  }
}

///|
fn decode(json : Json) -> Book? {
  guard id_of(json, "version") == Some(1) else { return None }
  let book = Book::new()
  if get(json, "calendars") is Array(calendars) {
    for c in calendars {
      if id_of(c, "id") is Some(id) && id < names.length() {
        book.visible[id] = !(get(c, "visible") is False)
      }
    }
  }
  if get(json, "events") is Array(events) {
    let seen : Map[Int32, Bool] = Map([])
    for e in events {
      guard id_of(e, "id") is Some(original) &&
        id_of(e, "calendar") is Some(calendar) &&
        calendar < names.length() &&
        @civil.parse_stamp(text(e, "start")) is Some(start) else {
        continue
      }
      let all_day = get(e, "all_day") is True
      let end = match @civil.parse_stamp(text(e, "end")) {
        Some(end) if end > start => end
        _ => start.plus(if all_day { 1440 } else { 15 })
      }
      let span : @civil.Span = { start, end, all_day, }
      if !span.valid() {
        continue
      }
      let id = if seen.contains(original) { book.next_id() } else { original }
      seen[id] = true
      book.events.push({
        id,
        title: text(e, "title"),
        calendar,
        span,
        notes: text(e, "notes"),
      })
    }
  }
  let s = get(json, "settings")
  book.first = index(s, "week_start", weekdays, 0)
  book.twelve = text(s, "time_format") == "12h"
  let a = get(s, "appearance")
  let c = get(a, "calendar_colors")
  book.appearance = {
    mode: index(a, "mode", modes, 2),
    neutral: index(a, "neutral", neutrals, 0),
    swatches: [
      index(a, "accent", accents, 0),
      index(c, "work", colors, 5),
      index(c, "personal", colors, 3),
      index(c, "side", colors, 2),
    ],
  }
  book.appearance.repair()
  Some(book)
}
