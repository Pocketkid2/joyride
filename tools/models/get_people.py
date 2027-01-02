#!/usr/bin/env python3
"""Downloads the people that tools/models/people.gd takes clothes, faces and hair from: 33 of the
Microsoft Rocketbox avatar library (MIT License), 1 GB.

    python3 -I tools/models/get_people.py FOLDER
"""
import hashlib
import os
import sys
import urllib.request

FROM = "https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/"
# Where each is, what its pictures are called, and the SHA-256 of its shape and of the pictures of body and head.
PEOPLE = {
    "Business_Female_01": ("Professions", "f014", "7a13fa1e633d7718fe53bc5a26d96552fd271db7dd48a4fe3ab93f520df23fc2",
        "168c58454bf7c28171c6f4bf2e7be2106bd0285aea576ff4076a2168d8d97aec", "8a4f4762f69b67a4f40e80436b66e359d319606874895e0e02e51aba15a9ffd2"),
    "Business_Female_02": ("Professions", "f015", "0819b017327f4293d522fea3f2dba94d1d8b2d408ec9253fb89f530523e24671",
        "60b84f3ba5315a76d324569e4ebee6d6bd7a461344158e5b0ef782d667db8285", "0df4e3f107cb1b06576894617121e53642e5b2d480b88c2a321ba2c4632a1014"),
    "Business_Female_04": ("Professions", "f020", "68515701a9fd49a3e1f3632314da5def1169fe35896d34fbb10c5dcd78f2ca18",
        "5bf0a4789c1bd3f73c63062c68dacc70c09144b0be48c08095e35ddbbb6f060a", "b2ea878de23e30d80ce5a1097b1a51b3736a4deee4c6b20dc8b3c996ac9a91a5"),
    "Business_Male_02": ("Professions", "m008", "8f00396b5038034bfa69d2f48b33d473ac2a99c915c9e265cb34f4e1ecea3374",
        "63155667b314dd4a3352dd6652ff47ac007010468c020fb4ae9cc7ed5b6c8065", "4a8a1591ef002a79518913fe47f33018341886bc956096a6f63f9fdace4b478b"),
    "Business_Male_04": ("Professions", "m015", "eb550af41c5a3db4218a22fed0f0c2033387152fd526c86a2d7a5663703125df",
        "cb5e2a26dbd67f2ebe4cae00c204d5740f17c3eeec3dd1376568df9f26f49ba6", "45c56d522276b146a824d76aaa7167d96f8b6a2849e0682246f4b161464e6e9c"),
    "Business_Male_05": ("Professions", "m016", "9df6ccb0a2cd72118a6377b966263c570710808655ced1ff075b0bc71a8f2b5d",
        "2c4b2bae2ce46ba75516ee23d4e58e63c75183fde3b9336f079f071d33276a89", "fc70452d6916baa122078ffe759a1278b8ae44993b3aa570c250b5d40f0ea666"),
    "Business_Male_06": ("Professions", "m025", "f0892405f3193c09c85a8391efd5219d8a6bc45ff293e6356175efd457e67b0b",
        "36abf3edc359181188961d24fa59e7140f32e2f328d1ba7b3d644aa8477b3a22", "5f0ab4b879f0bd8834390a2ad6f3c99b6a7821c6293ec1bcb17fa1ba87f0cf39"),
    "Business_Male_07": ("Professions", "m018", "efe9d0cda6fa6f9c8365e026d9cda1dbbd8903b624b56fee77027efcd3c9ad5b",
        "e95d6b706c641e72f45ab02191e8edc1af6b25839ae6362762b39d0958e4cea0", "2e25f8fd67c914a5c01ace3768b78584a778344793ac63982b33ac6e86f1eff2"),
    "Delivery_Male_01": ("Professions", "m112", "f45d05370f024308d577cb3a10586e775b8d2daf09249bb43fa9b316d7d5c20f",
        "11a38aea3b9298570f534c4c496f5db7ecfbbcec158f844bfb2c194ebc6d632e", "b71fec9a9ed3afde8002b5f101056f52a93982ee733e2573b8041fd8f28bb1d8"),
    "Female_Adult_04": ("Adults", "f004", "a1a0debc6851d0ffe2079b5743d3255ad115139ccd6f8c8fccfd52c49bef6dfd",
        "02c1362ed7daed6cb3aac33dc85f8e635c9be29265c7d96515c8ca7230c50781", "61b418a825e85514541f28c5968e9e0a0d1897506f7c7bccd27eef336e1473ef"),
    "Female_Adult_05": ("Adults", "f005", "fffbb46af5f0f0323abad47f04f6067ec6f8757a345d5e53804601bbb77feca4",
        "e15c1c5c0a7fca62be865c426c69ecad703da904d2456d040bbba73cedae8e81", "4e3be559aab4a52d5b55c65447daa8922e633cac049361386a185753d072f1e6"),
    "Female_Adult_08": ("Adults", "f008", "cf857fe04595edee9174caaf3f0d18dd5d5cc4d0702c8851f2cc413dd8cfea9e",
        "13fad57cdcfaee92264172ef076539d928bbc1ba86309f493cd7dae06137d4fa", "17e73fd0e0fb4e769b2a29c85922bad356a55d1fa0d4628c906ead0403793d35"),
    "Female_Adult_11": ("Adults", "f011", "713d79f1bf21e20e9c1e9ec4ed4d421c84c0466dfdeebf59d47af81b71b8ca88",
        "e9797c77c32009ba0485aa351876063daa0e88250fba4884377faf8cea1d5eb6", "f2439ebb800708c467f3cf0147568d3e9c3c61ac76977363fc992d16e8b38efe"),
    "Female_Adult_12": ("Adults", "f012", "e7f1d9af57cfbac0be76c2c31c9c695aec2204e09e6616abda61df71bf4a7f67",
        "7f517e4c12738bda2638786f8d6557920e3481a80a9b34d7af4f1c2f30e20dca", "1ae65738cd3660055236357a525c3dc8edda56e64a5275f5a083e8c7c356d941"),
    "Female_Adult_15": ("Adults", "f018", "49300e70f72ec0238a17ea583610d41fd34ae78135ee1c0fda5ed9493e49a56a",
        "d3e41b8a2845b2dd546c2ffb166b18541bf2937b8a336d6cadf4d4c725047df5", "48fef42795a7bc800c305de504126f079925f297ff19e0ed377eff2668eb81f8"),
    "Female_Adult_17": ("Adults", "f006", "777125303c2b4c493dce961b66cfc8c86ac69ee697c212ea9fe3107bfc45831f",
        "d657c9113b23c72a58bca56bcfe7c0956caea976a6144c3f53c0181b9f2b746d", "f23bfa861e036dc9a39ae8c6595bf0128f021eb762464e58f72907a9b49ecbfa"),
    "Female_Party_01": ("Adults", "f010", "8e957185ac7e6329fa948e268b2a995de4bb44cc9f440357c9c1598421978f87",
        "0edf3ed49427433e6a5d50c2016b099f5136202a234ab3a1dbb9bed564ea836b", "b35fa5c29ce12f156d2a6755d312a2635853ef821a5d21fa8e66d1fe2418e132"),
    "Female_Party_02": ("Adults", "f022", "6c63b11ab4f7b46498b6457854ffc3e679e1d837d885d10c2f567f5552405fe1",
        "04c895f50ea3129f8eb96163b3e136a6f2014d38d5c0194607d898c8aaf69121", "223acc647b67d74b23a1736727703acffe15a038c95ccd2843999639993c44e6"),
    "Male_Adult_01": ("Adults", "m002", "8d1edb51b4dc3427ae2456f4407fc105532c145dd019e53cd42bab31cc948a29",
        "6a048a6b2140a1f5293798ca286be64fd0de6d79572e1273ff5765bd578f463f", "f5b64e4894930d438f7c419c3c9d0bba1f95fa4de9af078b762ea55bfca1ab85"),
    "Male_Adult_02": ("Adults", "m003", "1c65e292e9057a23f7f70969f6971c631c1316fcaaf93e575a4557201c835018",
        "52ef8bad71600de972eabeab2845019cf8ce6e274f11b9c7fbd315566c51e232", "f7d7d06bc9e3bee73bb037a0c55ca2915593fa5ef7b08da3f6a59409ed5cfc8f"),
    "Male_Adult_04": ("Adults", "m006", "fe0d026bc59e7d7ea8f4049edf77ee8040e050224b44a10fb4727b9b3d6efba0",
        "8dd7a0a1de383bd295f9f6f42b4ab484b2afa4ab920521a161bd18b18c3aae0f", "e889edd96192a396efec0bf0baed370fdff4a8d3b2efdc3809722eb19cd21941"),
    "Male_Adult_08": ("Adults", "m014", "e0d979315a5f11050945522f9f084932807af2edeefbdb380a2c9aa36c9f9bb3",
        "9b6cef05b86497ffca6f131842950341302fa170e5ce3de1c2446501be774b91", "5d3723b8d6f6175b26adb1f2d46ade55b19630c2cee1bd2e43dbd293c6fa7d38"),
    "Male_Adult_10": ("Adults", "m024", "6a7a693d9a7ea6c866037f0cc8e45c5243bbcff008665b2ae505f72a6648ae00",
        "5424cf19d81306897f005a94e104cfff08dd0d75cba57734cc056baab85e12cb", "60e12ea8f638ddeb99f315a805b907c7ddbb5ea048234b0b1e58c5bfb8bc1dd3"),
    "Male_Adult_12": ("Adults", "m007", "b44fa6011b934abd69954fd6c5025c1e2011e05c7892acb6bbc2e9cf70a84014",
        "9e5951e67e90ade61f33c51c9673aa1b974358dac12dc0a9abdd4b281cda6b61", "164007a5ca94b3f84b04ab77a3a7bc49f65f12af4153781dcbf429589750f7c1"),
    "Male_Adult_16": ("Adults", "m019", "9c03f1142ddbca6592336f7823f39436635e996fccc3c2a0a9dc32535d6b706d",
        "537b0853dcec81c6e7dba07795273fa692f468c944fb57f9c2133ca9e57ef656", "e8ca7dabfcc79b31cd7e0f0fa4f58f718dcb4e79e48dcbd8d96ee11a9c332e7b"),
    "Male_Adult_17": ("Adults", "m022", "c1f5f218684baae3fb505f9b100af97953ac868f03e6a9b6b2c7365c353c05bb",
        "7efb4d7c5214b936f2db46285d33bb6b3f47d84faf1a3f8737957d631a270215", "47ceae79a6d3760bbecf4302d5b9c647429943d48cc7ea25ac4696b363e5ea9c"),
    "Male_Adult_20": ("Adults", "m027", "78c6ffd6899afe415f7e22f088ac36f153046592a6867e5a9e80a10695d996c6",
        "54cf6fe03676bea4cd9190ee2057c826e43f49d2f82170a92d1c0413eb153500", "61c117bea375ea983f697c5b1acdf0ebff86ff69e21c956d27d10bc4ecc9be63"),
    "Military_Female_01": ("Professions", "sf003", "f4601e48c9a6725fecdb092caa37d5dff85bd22df2744d2de21af0c6bf06b563",
        "48ca7fafcad34093f9820343efea471fd4aa917a43b98a883c5c75b4b0a2bbe9", "cf0b85248e09c2782d1ab52e5b0a38581e3620cda6d7dfdb7a69b3cd69c6656f"),
    "Military_Male_01": ("Professions", "sm002", "b041e9a605a9bead434a9d1ec51fec42e4118f1a991f373de945d69c87de0c59",
        "40a1afc4dfac8bebf1c61c36819a17fbe3bda0a3132da0b3a1aca3792e79d32d", "b936215716e3caeed3f6a1d2462bef885022e11593659f4ddf531a138ed5ddcd"),
    "Pilot_Female_01": ("Professions", "f168", "d0e94f954560ce358836c20568179b71ce1a307ef033c5554e7e8e2846a6c603",
        "546c25b285897fb209dd602acd48f25f630cce4f464b389faa9aaa346b95c3b0", "23ae16d91cd2e44102edbb50d3621262aae7e179e64957a1ae81bf80c90eeba4"),
    "Security_Male_01": ("Professions", "m171", "e9fe24aef03e3e154166ee14b19059c19f911ba13f4b4ddee3978e169bfd8912",
        "aeaef5cf2f9a6ee27d7738cc822b4f366d1764c24640a819288263777af3e72d", "f1e2485d58b14302d3a7bb9fd0587e8d0d2301458a6ca569c99a89c0426802e0"),
    "Sports_Female_01": ("Professions", "f021", "bffe0031e0f3089e1aebb6a2c07e1fb6a12373c4811a5d0ed41a7f415f858c37",
        "eeeb2aca844eac397d7b132796fe16608cc21a6df43a81482f1b6300eaf4c140", "cf0b85248e09c2782d1ab52e5b0a38581e3620cda6d7dfdb7a69b3cd69c6656f"),
    "Sports_Female_02": ("Professions", "f013", "b96d9952e6e5d232ddd12e0ec844e371623d9922d03c73814299fd4dbc0a9710",
        "d1d1dc4329a9cde21dc3692cc5865f7875f29acf70bf242dbe8c949e9be512c9", "192d496753a7e6de81aea9fa804b140d64e5d8276e296ea39978632d7aa0dd3e"),
    "Sports_Male_01": ("Professions", "m021", "dc63f02885e37786e0ed5c4d441f565dcfab4eac71f31a208edca74fe5cea8ed",
        "339b846c274d2b8cb5d717ddd3cbc18a9623cc3f4fd8aa7430232c57376feb72", "8edb8b17ddcc2da63ae9531da3f6dccbe75dcfe26519b79faa4110c0c84e1664"),
    "Sports_Male_04": ("Professions", "m026", "55489f2b44880684c304be589667d12ebf86d35ee513f2e09ff3fbd9783f9f4c",
        "18450cf17ca22c11dcadac16bb27a546a264b8d17a70721b58e311cd23e7d04c", "2c46317dbf7c1f746b3d13ed51bef2c1e04241896ab6ce44390d17b3c8199d4f"),
}

# Some have one more picture: of hair that one can see through, or of what hangs on a belt.
MORE = {
    ("Business_Female_01", "opacity"): "2bbcf46ac04f0e913e06e36c90a7d53198c7db99d614c70dca80f0d1a95d8390",
    ("Business_Female_04", "opacity"): "d6bb4ddde05c1dcddd829db99e0f0ef4416d05cdb94e1e6770779724aa3f696f",
    ("Female_Adult_05", "opacity"): "8573246d70931d4a2b0fc330024c2b3df4f450de368b4eedd21bb3276855d456",
    ("Female_Adult_08", "opacity"): "9d2fdbbf9df2ecbb34082541c82bf1d464fbddc3b5f8683d0ea060a667cdeb8e",
    ("Female_Adult_11", "opacity"): "07d5e246c49b95a15c336e4135d1d9a5cebfe2e3cb68b6041346ddf8c61b12f0",
    ("Female_Adult_17", "opacity"): "2ce67c662cf20256c8bf0713e4aeff5f7be0ae3cee981df119dbc7d32111e3d0",
    ("Female_Party_01", "opacity"): "8b32dbe28c4f80a59f992e18af5d45b26e3627131370651aa94062a01e9bb984",
    ("Female_Party_02", "opacity"): "9ef9f2e4612be753d65290e8a7388cad8c792b0fcb8c4f1c24c4297aa2ee448b",
    ("Male_Adult_01", "opacity"): "53818d3f45519451edd2bc60d6e59cd4057ecd381827463c5503da0439d0a5cf",
    ("Male_Adult_02", "opacity"): "2c0751e05d78587d3898ce60bbea8b3f23e78150b7e497b7e97fe8c66e91ee1e",
    ("Male_Adult_04", "opacity"): "3c5656dbad4872676c9469f6da09690c0e891148394165dda11b265cb2b014c0",
    ("Male_Adult_08", "opacity"): "282684b09dd7e3b7b521387240855773f419a90c67ba58ff9ad478a7ec01cc93",
    ("Military_Female_01", "equipment"): "745c88ba0b084397b5def5888b70a9ed4fc637b5ab11573485ff0b8ce830911a",
    ("Military_Male_01", "equipment"): "e90b760549eda17b25b79cbfc2a831212a2791dd738bcea08f3e8941f0b0cfe3",
    ("Military_Male_01", "helmet"): "a36cd586d57d01a6febfd3ade796437a4507196595b93e65285d73a1d3eeb414",
    ("Security_Male_01", "equipment"): "069c323e20382a405b17884ea187997a52e4711df856d9a21c019955848d885e",
}


def get(path, to, sha):
    if not os.path.exists(to):
        ask = urllib.request.Request(FROM + path, headers={"User-Agent": "generic-client/1.0"})
        with urllib.request.urlopen(ask) as r:
            got = r.read()
        with open(to, "wb") as f:
            f.write(got)
    with open(to, "rb") as f:
        if hashlib.sha256(f.read()).hexdigest() != sha:
            sys.exit("Not the file it was: " + to)


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    folder = os.path.abspath(sys.argv[1])
    for name, (kind, tag, shape, body, head) in PEOPLE.items():
        into = os.path.join(folder, name)
        os.makedirs(into, exist_ok=True)
        at = kind + "/" + name + "/"
        get(at + "Export/" + name + ".fbx", os.path.join(into, name + ".fbx"), shape)
        more = [(what, sha) for (whose, what), sha in MORE.items() if whose == name]
        for what, sha in [("body", body), ("head", head)] + more:
            picture = tag + "_" + what + ("_color_acu.tga" if name.startswith("Military") and what != "head" else "_color.tga")
            get(at + "Textures/" + picture, os.path.join(into, picture), sha)
        print(name)


main()
