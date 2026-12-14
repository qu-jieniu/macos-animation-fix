import random
random.seed(1)
rows = "\n".join(f"<tr>{''.join(f'<td>{random.randint(0,99999)}</td>' for _ in range(8))}</tr>" for _ in range(400))
cards = "\n".join(f'<div class="card"><h3>Card {i}</h3><p>{"Lorem ipsum dolor sit amet, consectetur adipiscing elit. "*6}</p></div>' for i in range(120))
for name, hue in (("a",210),("b",20)):
    open(f"{name}.html","w").write(f"""<!doctype html><html><head><meta charset=utf-8><title>bench-{name}</title><style>
body{{font:15px -apple-system;margin:0;background:linear-gradient(hsl({hue},40%,95%),hsl({hue},40%,85%))}}
.grid{{display:grid;grid-template-columns:repeat(auto-fill,minmax(220px,1fr));gap:12px;padding:12px}}
.card{{background:#fff;border-radius:14px;box-shadow:0 6px 20px rgba(0,0,0,.18);padding:10px}}
table{{border-collapse:collapse;margin:12px}} td{{border:1px solid #ccc;padding:3px 8px}}
</style></head><body><div class=grid>{cards}</div><table>{rows}</table></body></html>""")
