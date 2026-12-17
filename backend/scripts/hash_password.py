from getpass import getpass
from argon2 import PasswordHasher

password = getpass("Contraseña administrativa: ")
if len(password) < 14:
    raise SystemExit("Usa al menos 14 caracteres.")
print(PasswordHasher().hash(password))
