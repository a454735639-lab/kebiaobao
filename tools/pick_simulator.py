"""CI 里挑第一个可用的 iOS 模拟器（输出 udid）。"""
import json
import sys

devices = json.load(sys.stdin)["devices"]
ios_runtimes = sorted((k for k in devices if "SimRuntime.iOS-" in k), reverse=True)
for rt in ios_runtimes:
    for dev in devices[rt]:
        if dev.get("isAvailable", True):
            print(dev["udid"])
            sys.exit(0)
sys.exit("no available iOS simulator")
