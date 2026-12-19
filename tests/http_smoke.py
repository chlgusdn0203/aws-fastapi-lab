"""Run against the isolated lab stack. The healthy scenario writes a test record."""

import argparse
import json
from urllib.error import HTTPError
from urllib.request import Request, urlopen
from uuid import uuid4


def check(base_url, path, expected_status, *, data=None):
    body = json.dumps(data).encode() if data is not None else None
    request = Request(
        f"{base_url}{path}",
        data=body,
        headers={"Content-Type": "application/json"},
    )
    try:
        response = urlopen(request, timeout=12)
    except HTTPError as error:
        response = error

    with response:
        if response.status != expected_status:
            raise SystemExit(f"{request.get_method()} {path}: expected {expected_status}, got {response.status}")
        payload = json.load(response)
    print(f"{request.get_method()} {path}: {expected_status}", flush=True)
    return payload


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("scenario", choices=("healthy", "db-down"))
    parser.add_argument("--base-url", default="http://127.0.0.1:8086")
    args = parser.parse_args()
    base_url = args.base_url.rstrip("/")

    check(base_url, "/health", 200)
    if args.scenario == "db-down":
        check(base_url, "/ready", 503)
        return

    check(base_url, "/ready", 200)
    value = f"ci-smoke-{uuid4()}"
    created = check(base_url, "/records", 201, data={"value": value})
    record_id = created["id"]
    expected = {"id": record_id, "value": value}
    if type(record_id) is not int or record_id <= 0 or created != expected:
        raise SystemExit("POST /records: response differs from the submitted record")
    if check(base_url, f"/records/{record_id}", 200) != expected:
        raise SystemExit("GET /records: stored record differs from the submitted record")


if __name__ == "__main__":
    main()
