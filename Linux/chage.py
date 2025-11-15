import os
user = ["benjamin", "jpearson", "hspecter", "llitt", "dscott", "nnesbitt", "pporter", "kbennett", "mross", "rzane", "dpaulsen", "shuntley", "jpomaville", "sbandaru", "sthomas"]
for u in user:
  os.system(f"chage -m 7 {u}")
  os.system(f"chage -M 15 {u}")
