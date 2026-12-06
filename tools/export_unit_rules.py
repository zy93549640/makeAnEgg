"""Export 策划文档/单位生成参数.xlsx. Requires Python and openpyxl."""
import json
from pathlib import Path

from openpyxl import load_workbook


ROOT = Path(__file__).resolve().parents[1]
STAT_KEYS = ("hp", "strength", "spirit", "technique", "agility", "fortune", "defense", "spell_defense")


def require(condition, message):
    if not condition:
        raise ValueError(message)


def build(workbook):
    def rows(sheet):
        return [r for r in workbook[sheet].iter_rows(min_row=2, values_only=True) if any(v is not None for v in r)]

    stats = {}
    for key, label, low, high, apt_low, apt_high in rows("属性范围"):
        require(key in STAT_KEYS and key not in stats and isinstance(label, str) and label.strip(), f"属性字段或显示名无效: {key}")
        for a, b in [(low, high), (apt_low, apt_high)]:
            require(type(a) is int and type(b) is int and 0 <= a <= b, f"{key} 上下限无效")
        stats[key] = dict(id=key, label=label, initial=[low, high], aptitude=[apt_low, apt_high])
    require(set(stats) == set(STAT_KEYS), "缺少属性字段")
    params = {}
    for key, value, _ in rows("生成参数"):
        require(key not in params and type(value) in (int, float), f"参数值无效: {key}")
        params[key] = value
    for key in ("version", "initial_step", "aptitude_step"):
        require(type(params[key]) is int and params[key] > 0, f"{key} 必须是正整数")
    for key in ("primary", "secondary", "weak", "normal"):
        require(params[key] > 0, f"{key} 权重必须大于零")
    for kind in ("initial", "aptitude"):
        require(0 < params[kind + "_noise_min"] <= params[kind + "_noise_max"], f"{kind} 扰动范围无效")
    require(0 <= params["inheritance"] <= 1, "inheritance 必须介于 0 和 1")
    budgets = {"initial": [], "aptitude": []}
    for kind, low, high, chance in rows("总预算"):
        require(kind in budgets and all(type(v) is int for v in (low, high, chance)), "预算类型或数值无效")
        step = params[kind + "_step"]
        floor = sum(s[kind][0] for s in stats.values())
        ceiling = sum(s[kind][1] for s in stats.values())
        require(all((s[kind][1] - s[kind][0]) % step == 0 for s in stats.values()), f"{kind} 属性上下限与步长不匹配")
        require(floor <= low <= high <= ceiling and (low-floor) % step == (high-low) % step == 0 and chance > 0,
                f"{kind} 预算不可达: {low}–{high}")
        budgets[kind].append(dict(low=low, high=high, chance=chance))
    for kind, bands in budgets.items():
        require(sum(b["chance"] for b in bands) == 100, f"{kind} 档位概率之和必须等于 100")
    return dict(parameters=params, attributes=[stats[k] for k in STAT_KEYS], budgets=budgets)


if __name__ == "__main__":
    source = ROOT / "策划文档" / "单位生成参数.xlsx"
    workbook = load_workbook(source, read_only=True, data_only=True)
    try:
        rules = build(workbook)
    finally:
        workbook.close()
    output = ROOT / "data" / "unit_rules.json"
    output.write_text(json.dumps(rules, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(output)
