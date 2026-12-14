def bd(*a):
    r=subprocess.run(["betterdisplaycli",*a],capture_output=True,text=True); return (r.stdout+r.stderr).strip()
