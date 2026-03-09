def kurt():
    print("kurt")

def kaj():
    print("kaj")

for name in ("kurt", "kaj"):
    print(name)
    locals()[f"{name}"]()
