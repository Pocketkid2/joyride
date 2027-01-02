#!/usr/bin/env python3
"""Downloads what tools/models/people.gd and moves.gd make the people in the game of: clothes, faces and
hair of 50 people of the Microsoft Rocketbox avatar library (MIT License) and recordings of how those move,
and how a body of MakeHuman's changes with its numbers (CC0). 1.7 GB.

    python3 -I tools/models/get_people.py FOLDER
"""
import hashlib
import os
import sys
import urllib.request

ROCKETBOX = "https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/"
FROM = ROCKETBOX + "Avatars/"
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
    "Male_Adult_05": ("Adults", "m009", "cd0e17505d7b4148cf3b19ccdec9a90f063671f841b60d193d3527a0980052d0",
        "cf5704a0c083d57dab9b7cfdb797d8440fffd0128c7b560b8daad15c5dbcaad7", "2ff27ddb9b4b63ec75ab121813890c34be569c26de99687cbf29e84cb814a22e"),
    "Male_Adult_07": ("Adults", "m013", "acad3095ae886a583ec5f30878123b933f2cd5f24030c4bcddc000113a75c0cb",
        "60aa05b5c4bca75696619faba64e9601eb8ad13911b0ae5c541ef420a830f268", "a3db4a4013f39b2e38f307588b5353398e08b6fa017f5e2554287be19f454789"),
    "Male_Adult_11": ("Adults", "m001", "e31f5cf98667a93861ac69da3f12aabe36b896c802a550b2799ecc18c8af0eb8",
        "6e41493d53f3c52d59d70d0eb299b580e7e1895a599ee5843689691d20f9ca9f", "75a2f5e67d9f2c43e83f2fa29e70c1e9bd83e5f2704e563997ae914f03f9771b"),
    "Male_Adult_13": ("Adults", "m010", "2898a6ff32144aed2fa57f383dfb9401580ad8b6f2c2857d06a7efdfe94b3f9a",
        "af8d799127f243c9db2134de1fe1b93d99eacee4affadf27d5af77bb57b1db89", "101064ec2886fc74a20e1c6e2b81b0c2596f25614fb5d9aa2d01cab7337e2b09"),
    "Male_Adult_03": ("Adults", "m004", "7064a9f50c95975c6d64ab0c5f5504364bad4ac987750728d0b5f1788fd59dcf",
        "13686c52f5a8552a7263545f22d79aeef7269112f8b48fc1e7864a13de0b045b", "96130ef4c94702d8ee6004ce7d1c48f4b5fb6383ad70410f7316ff4031b031e4"),
    "Construction_Male_04": ("Professions", "m103", "cc42e4e17bdf4a46a3225f81ab9dfe0066ad2b2fe8b64f1d96a920ceb9635779",
        "80e27cd65c5f4f81becbb47221c6a7ca82e29e3ac69b361fa188bb824d29e7c4", "159faae75fa8bbb31831718c55f327423e82f32f6799cf482d9e6193e686151f"),
    "Construction_Male_08": ("Professions", "m108", "531dcbf7d42a619bd2d462cac16eb1ebb4098ab68bbd179275cea44089930edf",
        "1d7cc8b2e04c1664de8243642ffdbb21b97ddc8d004819b13a2bba0123f53145", "828e8922f487dcb20ef366cf4a90c749d41033b87bcd232154993a0c88a5db1e"),
    "Wood_Male_01": ("Professions", "m110", "a484e5b447a7297cb12b71e5d2d7dee94d789d7a8d1a43db5afaef632f433e80",
        "40dae9f97393da399ed58cc8b1eb08c7a5130709a349a723641f8413319d8183", "76a0ac7757ff6fa6336d95f8c18493814e8cb21a6c261947f46998c1357c2b40"),
    "Female_Adult_01": ("Adults", "f001", "8cbaf86576004b96469bc80df123b97fef788f4a7bb3f3eaa616fcfaf55698a3",
        "c038b01c5d05831c3f4e8c6daa18394e8a4851372acd3fcbdf30e7ee53c56cae", "0d3153c59c54908d5f5194ffe3a7d882351f0dd74f9ef44ab3a2f164a3bf9d8e"),
    "Female_Adult_03": ("Adults", "f003", "d8930ca41e72166310622c9ffacd752d93459518ca5e59c84a32b07a10acaebd",
        "fc22fd6bd6686d5638bab7d24cdb435d180e6065325796b41b1966f047843e2c", "4c45609d3385a5358378424f72615637e061ff56c66343a71045adc04b7a27df"),
    "Female_Adult_07": ("Adults", "f007", "faaa677ad270784b87538d16839c179b0930a121fa0bb3fed8f3ed189b33a98a",
        "9a2e740bce46ff2e00c8a24074ee28a1d63198024d03718d5fde6cbfe7ef0fd3", "65e399a091d27b2e66f202ba3628c270f513f80a1ea5776771f5e9239ddeed15"),
    "Female_Adult_09": ("Adults", "f009", "a578ec65cabf169d7b13c0bb0a6c472e898857e81f6207b2af7f846d8b0d8523",
        "7e2a7688798489cb2a124947c581c1f5c0cd62b36303d5cee1d9b0baf320724b", "b311e6f30a9b587d62e4fd301354b24ea7f58a6cdf2c39abb73d46d9d40e799a"),
    "Female_Adult_13": ("Adults", "f019", "cbfa41f09859179bba873d70bd075ce910d298fce8b2a74e4920049b33f0402b",
        "ad4ae502d585441ab9344e9c9819b6af077d56f11dac1b45ed7edbafd27b2007", "b2443eb8a3c247021dec33c12ff87960904c35196c31e0dfd94adab1caacc8c4"),
    "Female_Adult_14": ("Adults", "f017", "63d32ecd1fd6427050616fe3e2277011ea7442d019bb0b61dfdd5299587467f4",
        "feed2c59b6c4eb2f673cd37d92392686867b4507adf4862c2c3e579f0df51b94", "c5805bb8b3a1c1ddae011696ee742747c9efefa4be5db4a059251c452031023a"),
    "Construction_Female_01": ("Professions", "f101", "17d236c4e880bc10742a48dba643dc4cc13cd408bc10a18608de7a6cdb8b1e3b",
        "1d7cc8b2e04c1664de8243642ffdbb21b97ddc8d004819b13a2bba0123f53145", "2c97fa8deac807f40ddb43b628f5ac6ec6866dc9429d17ade1a54a4323ab2e4a"),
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
    ("Male_Adult_05", "opacity"): "959801169cfd2274b72d8c7a052d4b83029c5f9a8afddf8d69837361fd411cf2",
    ("Male_Adult_07", "opacity"): "d5b075decc3904150c0af6afabae65bd66ceb8a5c6b192e93557e094f9af605d",
    ("Male_Adult_03", "opacity"): "7b7255ae4042577edbf3dff253b2a32231db6fe281cd8781306d9e26fcf9d03a",
    ("Construction_Male_04", "helmet"): "5b9f70e2cefb06ad4fdc76a5e3e84b35f9c72f07f397100c2ecc7eeccc3ea5b2",
    ("Construction_Male_08", "helmet"): "5b9f70e2cefb06ad4fdc76a5e3e84b35f9c72f07f397100c2ecc7eeccc3ea5b2",
    ("Female_Adult_01", "opacity"): "12c9c366814e665687fe64056421213686b50a972a5ad47295f247d6a8ff7369",
    ("Female_Adult_03", "opacity"): "31c5ae34c355c71aef8ec8c67ece37009f385a1081db378df5e7987158aec523",
    ("Female_Adult_07", "opacity"): "c7c59dfb5f79160ac7cb88091b7c3e9148f9868008915f35ebfe29dc34e917c1",
    ("Female_Adult_09", "opacity"): "868688524e4427758e716da5cc9bc3a6c6b35cf640e4fbe81c99618a750babf4",
    ("Female_Adult_13", "opacity"): "c01fb95dab617aed3b8ff67b9ecf4b16bc5fe6bb6518245b0a5aacffec39087a",
    ("Female_Adult_14", "opacity"): "2d72503c645408d279d691e2545eddb446b82db57a7519f537bb8fe33fde26aa",
    ("Construction_Female_01", "helmet"): "5b9f70e2cefb06ad4fdc76a5e3e84b35f9c72f07f397100c2ecc7eeccc3ea5b2",
}

# How much MakeHuman's body moves for each of its numbers, and the skeleton in it.
MAKEHUMAN = "https://raw.githubusercontent.com/makehumancommunity/mpfb2/9c4e3d58dda3e4b300818143049d997345bae2f9/src/mpfb/data/"
SHAPES = {
    "3dobjs/base.obj": "8e761e6624b8f54536409135d1636da63b32486a90d4897f84e121d144f6fb4c",
    "targets/cheek/l-cheek-bones-incr.target.gz": "ea5aa60abcc2926e61cdabf5d40701c2b23b3f8027f949cea0b80bcbc55df301",
    "targets/cheek/r-cheek-bones-incr.target.gz": "c608528b9e5e1c670179cfb502dab3d9478a77bb942f7c8186cd072a7369e9b9",
    "targets/chin/chin-bones-incr.target.gz": "72c76aeb7956fb083aaf0d5efa00b2cdfa0f328eefc01d5e28f4610719de50c3",
    "targets/chin/chin-height-incr.target.gz": "4f05b61b39266801b0a333c208d274ff109250fe9e4512c486a455806878e15c",
    "targets/chin/chin-prominent-incr.target.gz": "e0d5ec5e213b88719def0f43ddaa7107796fc02f7447e2b2f140d9fe513a6ac8",
    "targets/chin/chin-width-incr.target.gz": "68764b6ec7c923597beaaf643f71c41f00c93639d9bb522c169c279db2ad299e",
    "targets/ears/l-ear-scale-incr.target.gz": "6c49a5db6e24e7d026dc109292daf38414b90d9e52ed97c81e84f40cd47f107a",
    "targets/ears/r-ear-scale-incr.target.gz": "a3d8c08e86449d1c9c03bc00e58418e0d633a5f7f4ad745c2b9eacf88e6bcd50",
    "targets/head/head-oval.target.gz": "057eea7c5535c325493b9107228052b03c78fac1bcb24905313fae6351179cb8",
    "targets/head/head-round.target.gz": "9c5661568155231f4c5f13b0d332c09b0c27452cafc02f5685ff4d7c69010f50",
    "targets/head/head-square.target.gz": "94b484ae145970e5368706d4f42711f50e18fcbf7d9f1ee800572c3fa69f855a",
    "targets/hip/hip-scale-horiz-incr.target.gz": "12eab540daee8f1aa7fa06b9ca18224c987b057da369a2f4870228470b8d933a",
    "targets/macrodetails/caucasian-female-young.target.gz": "e9d6212373ac5f1e2c596fa145e363385f4d169c3c6c88ede3bab93b681af041",
    "targets/macrodetails/caucasian-male-young.target.gz": "ffe69537e53148edff2776204ba48cf3bf1f3cbc72966592c8a562ab80b07333",
    "targets/macrodetails/universal-female-young-averagemuscle-averageweight.target.gz": "30046c85a461249824548d5319d74c16392842a1ee00ca9a4485ea3eeb06e2e8",
    "targets/macrodetails/universal-female-young-averagemuscle-maxweight.target.gz": "eaec00c7fe67738765170b94648e6cdf1078ff15a2c0f745645750eb6fef45bf",
    "targets/macrodetails/universal-female-young-averagemuscle-minweight.target.gz": "5c65527e5d6e83b98ffa3da5bd61372eff70f89e95585bdacd0e3f70e48062aa",
    "targets/macrodetails/universal-female-young-maxmuscle-averageweight.target.gz": "b1b77fc23f47ebe4a47b14651aadcedf44b2d9c2a1323fbda396952b98632627",
    "targets/macrodetails/universal-female-young-maxmuscle-maxweight.target.gz": "6a36ca389bd4ba5e2efe1f885d493e19096cd12d2ae7c810add715f6d9fff0f2",
    "targets/macrodetails/universal-female-young-maxmuscle-minweight.target.gz": "f67344b6aa1808737d78b619c062effe04aad0bfe67e9f80fa6294e2eb5342a5",
    "targets/macrodetails/universal-female-young-minmuscle-averageweight.target.gz": "2d939513053fb4a58b6752457c00419c0a2b6a658f0f034dc079d59e19931627",
    "targets/macrodetails/universal-female-young-minmuscle-maxweight.target.gz": "bb8da1aa94cecd782ae0d2b58067204589a06e55915717d5852452d60aa751e7",
    "targets/macrodetails/universal-female-young-minmuscle-minweight.target.gz": "18ecff47c3606608472afab0f79a88afaf0c3d5c139bf81c1ef7867a9a9b78a5",
    "targets/macrodetails/universal-male-young-averagemuscle-averageweight.target.gz": "e814651195c53971503d9823d6841216718a561951ef064f81d132297f4fa494",
    "targets/macrodetails/universal-male-young-averagemuscle-maxweight.target.gz": "13b79074ecf00a0d028495a51865ae9e86c06b5801b6a614257b455ffbec7d10",
    "targets/macrodetails/universal-male-young-averagemuscle-minweight.target.gz": "e4a993057e265088e082ee2aeccc860505e759b27251dc63a78314e1f8c78a16",
    "targets/macrodetails/universal-male-young-maxmuscle-averageweight.target.gz": "833caafc302bd9306de494f32ee1bc51d3a2e6641183329b031ac06ef0f4277e",
    "targets/macrodetails/universal-male-young-maxmuscle-maxweight.target.gz": "4c88d7850d64ae8a455bd375755769a2153cce98a7e0b1acce6fa0454083d14d",
    "targets/macrodetails/universal-male-young-maxmuscle-minweight.target.gz": "0323cb5c604d13207d1a10ade8ce165df1cbf14d91de48ad959a082297669905",
    "targets/macrodetails/universal-male-young-minmuscle-averageweight.target.gz": "d1c0a768f42219e9630f08805939510efbe2a390b451fa52cc575205bc761d7e",
    "targets/macrodetails/universal-male-young-minmuscle-maxweight.target.gz": "5cd87b8e6856a3e9e6b71d15580e1ae9b058f478ce8c1ea73c1b145df9c8e0e6",
    "targets/macrodetails/universal-male-young-minmuscle-minweight.target.gz": "166a31465a2790a321e55e274a7f43c56bfe58ad1cf443afacd45a7a23abf407",
    "targets/mouth/mouth-lowerlip-volume-incr.target.gz": "6eefdf010318ac86aa59aeefffdf1f7e566f280a04e9843003b0543b4dc99179",
    "targets/mouth/mouth-scale-horiz-incr.target.gz": "3bd6ff8195f77f0bcb586f3efec0eea1ae615eecba516e4d121025e40ed0ead2",
    "targets/mouth/mouth-upperlip-volume-incr.target.gz": "e11c109910b3941d5b6c809f6a1c28c12bf08f67f5c126d109002c1aacd43ef6",
    "targets/neck/neck-double-incr.target.gz": "cbdf3ac1e7f27d0a7f0fcc6e9aec9e9ac09de41dfcc77e1dd9b8f0f303b16e2a",
    "targets/nose/nose-flaring-incr.target.gz": "36413e04c15c2672d1b158621381c793c6fc2228ea4626cec70afbbf746528a2",
    "targets/nose/nose-hump-incr.target.gz": "ca6649d78752cca02fdb37f10804e021713b4fbfe2f85136e12b5787cc654aa6",
    "targets/nose/nose-scale-depth-incr.target.gz": "49f63b72f04f637ed38061acce579c0948d29175d949bf21e6bfed354c0a10bf",
    "targets/nose/nose-scale-horiz-incr.target.gz": "ba550cc15c894a4412bb368acc92bd6ad94bbb63d0135c561fe30230ef6344bd",
    "targets/nose/nose-scale-vert-incr.target.gz": "63d297c237e7054a1ea700b83454ef508bf5f42ba8f2eb6bc1eb747ad261f34b",
    "rigs/standard/rig.game_engine.json": "b324ddb4b707721c19630bfadb87c3e3b38eed3b6e4590bb3cead43ea918f799",
    "targets/torso/torso-scale-horiz-incr.target.gz": "58978f5cd896b6c457c147a4312c76b079e499c9b721f06e735112df3ec0235f",
    "targets/torso/torso-vshape-decr.target.gz": "3167d202f7cfd8b34115a5e5f2d6bfb069590c4c3cf1f9e15561c2a79d9880a3",
    "targets/torso/torso-vshape-incr.target.gz": "e1fb879d1a59229f0127af161f7dcdb6a476b734ed3bcf84bea2b379590ce371",
    "rigs/standard/weights.game_engine.json": "9f4a773e74ce5ba08415b4f30070338e9f75bae5971b5075b10cd6b9caa58473",
}

# How people walk, run and stand there.
MOVES = {
    "static/f_idle_breathe_02.max.fbx": "6dbff3819459666b1ef7bd43e929e54e0a40628713b119edbfa2c18bfd4b051f",
    "static/f_idle_neutral_01.max.fbx": "fd68b33ea9e290dc734ca8c3a71ef5842bb2dfe719853ff84f6336d06d39fdcb",
    "xy/f_run_fast_01.max.fbx": "b4ec45c0413e382ab12b7c80ebd395b0bbb85006c5d103726d344ab7f7e543c5",
    "xy/f_run_neutral.max.fbx": "3665a15cc1fea263ffb642b22e0a12c7d3bc771fead869f8fec3959fbd584eeb",
    "xy/f_walk_cool_01.max.fbx": "6cf44c51d8cfed1bcd08f1e172b34a1ee5ccbb938530c599a0c2288a58005846",
    "xy/f_walk_fast_01.max.fbx": "3abb1346ade5949ba443aad90d28501cb0f3a85b3f25b7f9fb07475fac298891",
    "xy/f_walk_neutral.max.fbx": "e210c9e34949a4eacad0a85021d4d1a59aab177ca1737e6038309896147ebae2",
    "xy/f_walk_neutral_01.max.fbx": "20238709c689d46f5864aebaa58918cc1233cb9045b24aa4d58cf2752786a73b",
    "xy/f_walk_stroll_01.max.fbx": "799d6e7673faefab8f0a40ed095882852556d8964fecd099740207d0450c993b",
    "static/m_idle_breathe_02.max.fbx": "857e957cdf9eda42799563e5401ca0a57e5b586f71fe485dda7a0bf2843f6c58",
    "static/m_idle_neutral_01.max.fbx": "818cc185af21390575f7fbfdeb3012ba2ce5969fbcb220ea725a2617b339a6e2",
    "xy/m_run_fast_01.max.fbx": "81d096f62465ae038149e7726485133264e4a47d105d236370b00dc18c650526",
    "xy/m_run_neutral.max.fbx": "2f5647b86022ddbb702819ce939c7012e3636796fff93d1b979ea716a71dff5f",
    "xy/m_walk_cool_01.max.fbx": "401a790aeb084c43f0cfe7b01ded3a3c6d163985e1e4454acdabd72fbf968e17",
    "xy/m_walk_fast_01.max.fbx": "a8b7962c7dd016b1e9781a6c0983efbac62ad069feb2884d2b2e5686ffe90053",
    "xy/m_walk_neutral.max.fbx": "93089851a370e3a117a6bd04c002815f7133fce41c6271e9eb448ca1228b154f",
    "xy/m_walk_neutral_01.max.fbx": "e6805ae6b6b49fe10f06c1b17b14ddde90d09b9fea689ac34793df252f44dcd0",
    "xy/m_walk_stroll_01.max.fbx": "57356aae720f92b04996fbacc28d17039a0d7ecc7846e6560ddf6a35c271afa0",
}


def get(url, to, sha):
    if not os.path.exists(to):
        ask = urllib.request.Request(url, headers={"User-Agent": "generic-client/1.0"})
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
        get(FROM + at + "Export/" + name + ".fbx", os.path.join(into, name + ".fbx"), shape)
        more = [(what, sha) for (whose, what), sha in MORE.items() if whose == name]
        for what, sha in [("body", body), ("head", head)] + more:
            picture = tag + "_" + what + ("_color_acu.tga" if name.startswith("Military") and what != "head" else "_color.tga")
            get(FROM + at + "Textures/" + picture, os.path.join(into, picture), sha)
        print(name)
    os.makedirs(os.path.join(folder, "makehuman"), exist_ok=True)
    for path, sha in SHAPES.items():
        kind, _, name = path.rpartition("/")
        to = kind.removeprefix("targets/") + "_" + name if kind.startswith("targets/") else name
        get(MAKEHUMAN + path, os.path.join(folder, "makehuman", to), sha)
    print("makehuman")
    os.makedirs(os.path.join(folder, "moves"), exist_ok=True)
    for path, sha in MOVES.items():
        get(ROCKETBOX + "Animations/all_animations_max_motextr_" + path, os.path.join(folder, "moves", path.rpartition("/")[2]), sha)
    print("moves")


main()
