#!/usr/bin/env python3
"""Downloads the cars that tools/models/cars.gd makes the vehicles of: models by Daniel
Zhabotinsky (CC BY 4.0), as the collection Objaverse keeps them, 115 MB.

    python3 -I tools/models/get_cars.py FOLDER
"""
import hashlib
import os
import sys
import urllib.request

FROM = "https://huggingface.co/datasets/allenai/objaverse/resolve/main/glbs/"
MODELS = {
    "ace11": ("000-125/055ff8a21b8d4d279debca089e2fafcd", "ee239312a0f7f51f6a78c5fa09f60188347e85bcafc2f1f3177a8422467ba48f"),
    "kiri10": ("000-107/7fd6e15785fa4aa9bfd6e31eb7c97ba6", "6a3336e33bbda536b0f8736b531eb04fff9b66a1cb587af5c0aa1fca26eabde7"),
    "shvan92": ("000-087/09d718c9cf72401b8534d265a06a803f", "ac67cf2f6191059ab675606a4c8bbdb9c51de2d904a8fa919d040e896974dfff"),
    "saba95": ("000-106/3ab977050c334c13b6abb5de078b4957", "1989c089fd2b4813a27b56f857408a1d6d417f25a63d24ecc142e7247cfd1422"),
    "pickup89": ("000-089/6c48c94be8974dc7a5932f697c0ba68f", "5b1a31bb053d22f85cf39fb7fd22537204cb200d726d29c0be2e062a1299fb54"),
    "police80": ("000-024/61766c1e6e1e4b2b803c174f33433a74", "121d4b978461368aeae9fa774d06b32df2345c062ad68ef2d3b87c8faee30d34"),
    "urban10": ("000-005/2866efdfa943484391ef8313768e074d", "b951f07d92afbfb71dc2c5c3d23c78e5b2f86351f02c7e7bf3794ba1eade44e5"),
    "wagon84": ("000-124/aa0becb6e854422596cac6b21bf79787", "09205542726ddd90f0c0dc48cf946757339e4792bdc28e0bcafd87793b9261f1"),
    "phoenix71": ("000-071/955edc733c6d44fabc0ad7c246a15896", "4d8f55d0b5115a1d25af5ab4b9443d2d7f4b41e1ebc1103fcda34f9ecf36c2ac"),
    "compact07": ("000-110/25c6874d173a4f6ca63e150bbd505686", "8afdfb657b48d08bb2cd4e5d3590dd2f463894b7d199edc50e6630f3fc233109"),
    "taxi75": ("000-142/9e8f92a215784f3d8aaaaeab1bef54c4", "3ded27ed0dd75f23ee1906e2eca95b246aa189605d7c5aef433de3947c33b7f7"),
    "lct07": ("000-149/3be03b6a43aa41898c9ca806b8787052", "a77f386a822382e648b2423819f6e40614856521226a1952c442bd96d68e7312"),
    "ambulance92": ("000-046/2856dd3c61f940909dced9a5c0379484", "e70e73d2a8e949efe16884a8713555fe7e1d013379feb2ce6ca4b64258aab416"),
    "duntov57": ("000-010/a6840c4f4b4b45ca805d0f76e809f042", "ff00bdb31bf066eeb6c78047d348e7d4b48c7d8ba5612e99906886589f2b516a"),
    "bokaroo67": ("000-110/22015d1863d6455aa31cfd738b972c50", "cfba7a774202eb4c7add0b8cb5b63035dfd99454d5a94145f23434ca8f107c8a"),
    "negotiator80": ("000-078/892b2684fb37442299bfad9222cf331c", "69f41bfaa087f0caf7eeb4609309728f7cb26f461d048fc24ff6479c64b7e3c7"),
    "armored84": ("000-123/26e809cce40e4359a3199649f12ef295", "bf7a5fde953bf79657561b353789f07e5baed01f81e7e5951ed1b489cb94af6b"),
    "eugene65": ("000-043/22732575b0644cc9b65cf21857288189", "f6d57e25e619ce3d8c46a0ffbd6cab9d2d17c8db432692699fe80a428d548881"),
    "lct95": ("000-119/663a0953c038434a918cb85725c88ffa", "0a1cde10176f7e8e21b58c52a4dd7551c787472fe7f17c23b19aeb359a0f1005"),
}


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    folder = os.path.abspath(sys.argv[1])
    os.makedirs(folder, exist_ok=True)
    for name, (path, sha) in MODELS.items():
        to = os.path.join(folder, name + ".glb")
        if not os.path.exists(to):
            ask = urllib.request.Request(FROM + path + ".glb", headers={"User-Agent": "generic-client/1.0"})
            with urllib.request.urlopen(ask) as r:
                got = r.read()
            with open(to, "wb") as f:
                f.write(got)
        with open(to, "rb") as f:
            if hashlib.sha256(f.read()).hexdigest() != sha:
                sys.exit("Not the file it was: " + to)
        print(name)


main()
