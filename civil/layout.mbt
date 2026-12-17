///|
/// 一组相互连通的半开时间区间中的布局位置。
pub struct Placement {
  lane : Int32
  count : Int32
}

///|
/// 区间须按开始时间升序排列。首尾相接的区间可以共用一列。
pub fn pack(intervals : Array[(Int32, Int32)]) -> Array[Placement] {
  let result : Array[Placement] = []
  let ends : Array[Int32] = []
  let lanes : Array[Int32] = []
  let finish = () => {
    for lane in lanes {
      result.push({ lane, count: ends.length(), })
    }
    lanes.clear()
    ends.clear()
  }
  let mut limit = if intervals.is_empty() {
    return result
  } else {
    intervals[0].0
  }
  for (lo, hi) in intervals {
    if lo >= limit {
      finish()
    }
    let lane = ends.search_by(end => end <= lo).unwrap_or(ends.length())
    if lane == ends.length() {
      ends.push(hi)
    } else {
      ends[lane] = hi
    }
    lanes.push(lane)
    limit = limit.max(hi)
  }
  finish()
  result
}
