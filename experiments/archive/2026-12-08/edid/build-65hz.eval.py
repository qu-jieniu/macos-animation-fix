import base64, subprocess, pathlib
b64 = subprocess.run(["betterdisplaycli","get","--tagID=22","--osEDID"],capture_output=True,text=True).stdout.strip()
orig = bytearray(base64.b64decode(b64)); assert len(orig)==256
pathlib.Path("/tmp/dell-u3219q-factory.edid.bin").write_bytes(orig)
pathlib.Path("/tmp/dell-u3219q-factory.edid.b64").write_text(b64)

e = bytearray(orig)
def dtd(off):
    d=e[off:off+18]; pc=(d[0]|d[1]<<8)*10_000
    ha=d[2]|(d[4]>>4)<<8; hb=d[3]|(d[4]&0xF)<<8; va=d[5]|(d[7]>>4)<<8; vb=d[6]|(d[7]&0xF)<<8
    return pc,ha,hb,va,vb, pc/((ha+hb)*(va+vb))
native = dtd(0x36); print("native", native)
# CTA DTD5 (2048x1080@24) at 0xE5 -> replace with native timing @65 Hz (same porches, higher pixel clock)
print("replacing", dtd(0xE5))
e[0xE5:0xE5+18] = e[0x36:0x36+18]
pc = round(4000*2222*65/10_000)            # 10 kHz units
e[0xE5]=pc&0xFF; e[0xE6]=pc>>8
print("new", dtd(0xE5))
# Range limits descriptor at 0x6C: bytes +5..+9 = Vmin Vmax Hmin Hmax PclkMax/10
assert e[0x6C+3]==0xFD
print("old range", list(e[0x71:0x76]))
e[0x74]=150         # max H 150 kHz
e[0x75]=59          # max pixel clock 590 MHz
print("new range", list(e[0x71:0x76]))
for blk in (0,128):
    e[blk+127]=(-sum(e[blk:blk+127]))&0xFF
    assert sum(e[blk:blk+128])%256==0
new_b64 = base64.b64encode(e).decode()
pathlib.Path("/tmp/dell-u3219q-65hz.edid.bin").write_bytes(e)
print("diff bytes:", [hex(i) for i in range(256) if e[i]!=orig[i]])
print("bandwidth 8bpc Gbps:", 4000*2222*65*24/1e9, " 10bpc:", 4000*2222*65*30/1e9, " HBR2x4 payload: 17.28")