#!/usr/bin/env python3
"""
CampusFix Firestore User ID Migration Script
Migrates legacy `studentId` fields on staff and admin profiles in Firestore:
  - Role 'staff': copies `studentId` -> `staffId`, deletes `studentId`
  - Role 'admin': copies `studentId` -> `adminId`, deletes `studentId`
"""

import sys
import json
import urllib.request
import urllib.error
import getpass

API_KEY = "AIzaSyA6mBR0o19S-X05TFqhF6hzIL_vtNznx4Q"
PROJECT_ID = "campusfix-2ced9"

def sign_in(email, password):
    url = f"https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key={API_KEY}"
    payload = json.dumps({"email": email, "password": password, "returnSecureToken": True}).encode()
    req = urllib.request.Request(url, data=payload, headers={"Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as resp:
            return json.loads(resp.read())["idToken"]
    except urllib.error.HTTPError as e:
        err = json.loads(e.read())
        print(f"Error authenticating: {err.get('error', {}).get('message', 'Unknown error')}")
        sys.exit(1)

def get_users(token):
    url = f"https://firestore.googleapis.com/v1/projects/{PROJECT_ID}/databases/(default)/documents/users"
    req = urllib.request.Request(url, headers={"Authorization": f"Bearer {token}"})
    try:
        with urllib.request.urlopen(req) as resp:
            return json.loads(resp.read()).get("documents", [])
    except urllib.error.HTTPError as e:
        print(f"Failed to fetch users: {e.read().decode()}")
        sys.exit(1)

def update_user_fields(token, doc_name, new_field_name, new_field_val):
    # doc_name is full resource path
    url = f"https://firestore.googleapis.com/v1/{doc_name}?updateMask.fieldPaths={new_field_name}&updateMask.fieldPaths=studentId"
    payload = json.dumps({
        "fields": {
            new_field_name: {"stringValue": new_field_val}
        }
    }).encode()
    req = urllib.request.Request(url, data=payload, headers={
        "Authorization": f"Bearer {token}",
        "Content-Type": "application/json"
    }, method="PATCH")
    try:
        with urllib.request.urlopen(req) as resp:
            return json.loads(resp.read())
    except urllib.error.HTTPError as e:
        print(f"Failed to update document: {e.read().decode()}")

def main():
    print("=== CampusFix Firestore User Migration ===")
    email = input("Admin Email: ").strip()
    password = getpass.getpass("Admin Password: ").strip()

    print("Authenticating with Firebase...")
    token = sign_in(email, password)
    print("Fetching users from Firestore...")
    docs = get_users(token)

    migrated_count = 0
    for doc in docs:
        fields = doc.get("fields", {})
        role = fields.get("role", {}).get("stringValue", "")
        student_id = fields.get("studentId", {}).get("stringValue")
        staff_id = fields.get("staffId", {}).get("stringValue")
        admin_id = fields.get("adminId", {}).get("stringValue")
        name = fields.get("name", {}).get("stringValue", "Unknown")

        if role == "staff" and student_id and not staff_id:
            print(f"Migrating Staff '{name}': studentId '{student_id}' -> staffId '{student_id}'")
            update_user_fields(token, doc["name"], "staffId", student_id)
            migrated_count += 1
        elif role == "admin" and student_id and not admin_id:
            print(f"Migrating Admin '{name}': studentId '{student_id}' -> adminId '{student_id}'")
            update_user_fields(token, doc["name"], "adminId", student_id)
            migrated_count += 1

    print(f"\nMigration complete. Total documents updated: {migrated_count}")

if __name__ == "__main__":
    main()
