extends RefCounted
## Frame summaries shared with the developer FPS gate.

static func summarize(ms: PackedFloat64Array) -> Dictionary:
    var n := ms.size()
    if n == 0:
        return {"fps": 0.0, "low_1_fps": 0.0, "p95_ms": 0.0, "worst_ms": 0.0,
            "mean_ms": 0.0, "samples": 0, "median_ms": 0.0, "over17": 0, "over33": 0}
    var total := 0.0
    var over17 := 0
    var over33 := 0
    for f in ms:
        total += f
        if f > 17.0:
            over17 += 1
        if f > 33.0:
            over33 += 1
    var sorted := ms.duplicate()
    sorted.sort()
    var tail := ceili(n * 0.01)
    var tail_ms := 0.0
    for i in tail:
        tail_ms += sorted[n - 1 - i]
    var mean_ms := total / n
    return {"fps": 1000.0 / maxf(mean_ms, 0.001),
        "low_1_fps": 1000.0 * tail / maxf(tail_ms, 0.001),
        "p95_ms": sorted[mini(n - 1, int(n * 0.95))],
        "worst_ms": sorted[n - 1], "mean_ms": mean_ms, "samples": n,
        "median_ms": sorted[n / 2], "over17": over17, "over33": over33}


static func save(report: Dictionary) -> String:
    # Reports live outside game saves and settings.
    var folder := "user://benchmarks"
    var err := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
    if err != OK:
        push_error("Cannot create benchmark report directory: %s" % error_string(err))
        return ""
    var stem := "%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
    var path := folder.path_join(stem + ".json")
    var suffix := 0
    while FileAccess.file_exists(path):
        suffix += 1
        path = folder.path_join("%s-%d.json" % [stem, suffix])
    var temp := path + ".partial"
    var file := FileAccess.open(temp, FileAccess.WRITE)
    if file == null:
        push_error("Cannot write benchmark report: %s" % error_string(FileAccess.get_open_error()))
        return ""
    file.store_string(JSON.stringify(report, "  "))
    file.flush()
    var write_error := file.get_error()
    file.close()
    if write_error != OK:
        push_error("Benchmark report write failed: %s" % error_string(write_error))
        return ""
    var status := DirAccess.rename_absolute(ProjectSettings.globalize_path(temp), ProjectSettings.globalize_path(path))
    if status != OK:
        push_error("Benchmark report rename failed: %s" % error_string(status))
        return ""
    return path
