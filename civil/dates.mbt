///|
/// 日期用 Unix 纪元以来的天数表示，时刻记录本地钟表读数，不含时区信息。
#derive(Eq, Compare)
pub(all) struct Stamp {
  day : Int32
  minute : Int32
}

///|
pub const FirstDay : Int32 = -719162

///|
pub const LastDay : Int32 = 2932896

///|
pub fn date(day : Int32) -> @time.PlainDate {
  try! @time.PlainDate::from_unix_day(day.to_int64())
}

///|
pub fn today() -> Stamp raise {
  let now = @time.unix(
    (@env.now() / 1000UL).reinterpret_as_int64(),
    zone=@time.local_zone(),
  )
  {
    day: now.to_plain_date().to_unix_day().to_int(),
    minute: now.hour() * 60 + now.minute(),
  }
}

///|
/// 周一为 0，周日为 6，1970 年之前的日期也遵守此规则。
pub fn weekday(day : Int32) -> Int32 {
  ((day + 3) % 7 + 7) % 7
}

///|
pub fn week(day : Int32, first : Int32) -> Int32 {
  day - (weekday(day) + 7 - first) % 7
}

///|
pub fn month(day : Int32) -> Int32 {
  day - date(day).day() + 1
}

///|
/// 跨过较短月份时保留用户原先选中的日号。
pub fn shift(day : Int32, months : Int32, wanted? : Int32) -> Int32 {
  let base = date(day)
  let target = base.add_months(months.to_int64()) catch {
    _ => return if months < 0 { FirstDay } else { LastDay }
  }
  let n = wanted.unwrap_or(base.day()).clamp(min=1, max=target.days_in_month())
  (target.to_unix_day().to_int() + n - target.day()).clamp(
    min=FirstDay,
    max=LastDay,
  )
}

///|
pub fn Stamp::plus(self : Stamp, minutes : Int32) -> Stamp {
  let t = self.minute + minutes
  let minute = (t % 1440 + 1440) % 1440
  { day: self.day + (t - minute) / 1440, minute, }
}

///|
fn digits(s : StringView) -> Int32? {
  guard !s.is_empty() && s.iter().all(c => c >= '0' && c <= '9') else {
    return None
  }
  Some(@string.parse_int(s, radix=10) catch { _ => return None })
}

///|
pub fn parse_date(s : StringView) -> Int32? {
  guard s.length() == 10 && s[4] == 45 && s[7] == 45 else { return None }
  guard digits(s[0:4]) is Some(y) &&
    y > 0 &&
    digits(s[5:7]) is Some(m) &&
    digits(s[8:10]) is Some(d) else {
    return None
  }
  let value = @time.PlainDate::of(y, m, d) catch { _ => return None }
  Some(value.to_unix_day().to_int())
}

///|
pub fn parse_time(value : String, twelve~ : Bool = false) -> Int32? {
  let s = value.to_lower().trim()
  let pm = s.has_suffix("pm")
  let meridian = pm || s.has_suffix("am")
  guard meridian || !twelve else { return None }
  let raw = if meridian { s[:s.length() - 2].trim() } else { s }
  guard raw.length() == 4 || raw.length() == 5 else { return None }
  let i = raw.length() - 3
  guard raw[i] == 58 &&
    digits(raw[:i]) is Some(h) &&
    digits(raw[i + 1:]) is Some(m) &&
    m < 60 else {
    return None
  }
  if meridian {
    guard h >= 1 && h <= 12 else { return None }
    Some((h % 12 + (if pm { 12 } else { 0 })) * 60 + m)
  } else if h < 24 {
    Some(h * 60 + m)
  } else {
    None
  }
}

///|
fn two(n : Int32) -> String {
  if n < 10 {
    "0\{n}"
  } else {
    n.to_string()
  }
}

///|
pub fn clock(minute : Int32, twelve~ : Bool = false) -> String {
  let h = minute / 60
  let m = two(minute % 60)
  if twelve {
    let suffix = if h < 12 { "AM" } else { "PM" }
    "\{(h+11)%12+1}:\{m} \{suffix}"
  } else {
    "\{two(h)}:\{m}"
  }
}

///|
pub fn Stamp::iso(self : Stamp) -> String {
  if self.day == LastDay + 1 && self.minute == 0 {
    return "+010000-01-01T00:00:00"
  }
  "\{date(self.day).to_string()}T\{clock(self.minute)}:00"
}

///|
pub fn parse_stamp(value : String) -> Stamp? {
  if value == "+010000-01-01T00:00:00" || value == "10000-01-01T00:00:00" {
    return Some({ day: LastDay + 1, minute: 0, })
  }
  guard value.length() == 19 &&
    value[10] == 84 &&
    value.has_suffix(":00") &&
    parse_date(value[:10]) is Some(day) &&
    parse_time(value[11:16].to_owned()) is Some(minute) else {
    return None
  }
  Some({ day, minute, })
}
