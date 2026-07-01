import os
user = ""
users = []
while true:
  user = input(f"type in the user, last user typed {user}")
  if user == "":
    break
  else:
    users.append(user)
    os.system(f"echo {user} added to the list")
  
for u in user:
  os.system(f"chage -M 15 {u}")
  os.system(f"chage -m 7 {u}") 
  os.system(f"chage -W 7 {u}")
