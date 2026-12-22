package es.alesis.lifequest

// The first pack can be installed from a file, even without the network or asset
// manager. Keep this release pin independent of future downloaded manifests.
// scripts/pack_model.py checks it against assets/paquete.json.
internal val initialPack = PackSpec(
    revision = 1,
    size = 98442271L,
    hash = "6e26e17f50ee845e511b382109eecfe179f96200ecdd90d76b74dfca44d3628b",
    entries = mapOf(
        "Apache-2.0.txt" to DataInstaller.Spec(11358L, "cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30"),
        "CC-BY-SA-4.0.txt" to DataInstaller.Spec(20138L, "28a9529c7d0bb4dc51f4bf5c116a3d16ef247a052f7591466768ddf563fd1cf5"),
        "LEEME.txt" to DataInstaller.Spec(1658L, "6b40bebab8c00a7c96090d30185515cc8a512ab0daab7d5f71987388a9907cbf"),
        "es40.sqlite" to DataInstaller.Spec(20103168L, "38a2d2ac172cdb7d1c2f18a62283b63dfe85c5fe6e1d0880327f670fa2913aba"),
        "intent13_contrast.npz" to DataInstaller.Spec(975704L, "7aab805f4ce260a0217460165e9815c66f92be05bc9bf04a3b72c9d753386680"),
        "intent13_weights.npz" to DataInstaller.Spec(978487L, "14b8dcd5eab0a07334325fba4d834151b458e4391649bc8258f1b974e4a9e283"),
        "intent20_weights.npz" to DataInstaller.Spec(974103L, "32acd66b36e94cdcd2e4a36613cda8f0daf47cc4dfb88478042c6126a54789f5"),
        "meanings40.npy" to DataInstaller.Spec(86144L, "0710d9d221b98fbc88945c90ef6256f0edfddb664c24be378f83c0a8e1c55aac"),
        "model2.npz" to DataInstaller.Spec(2110230L, "077854c70b5a18fc269cf4d945b7c74ff5cd7fbf3429d8ac1b93c93618231380"),
        "model3.npz" to DataInstaller.Spec(2110230L, "bd1cfe19ea6a1f30f4bcc4fe7eeacece1dceab58d45e4064ed00fb544b38dfe3"),
        "model4.npz" to DataInstaller.Spec(2110230L, "f2b2b2dea26dbea8fb0d4e95f3452af2bb3faa315fdd9c3574280b98f44b6d5a"),
        "ownership_head_v2.npz" to DataInstaller.Spec(384014L, "bc5ca5f3062e6092fe5a24ca5432461b9f744498ec11bcc5241642f79e0f6756"),
        "selector.npz" to DataInstaller.Spec(1783L, "614e0edef72480293ada3bf7c037eaa9384aaeb2ad5587bd85833cb2fd3eea3b"),
        "semantica40.onnx" to DataInstaller.Spec(118412398L, "783fea82d71a58179b830a4dbd2d58447e640609e98eedf9ffa12622d375a672"),
        "slot_joint.npz" to DataInstaller.Spec(128834L, "a228ec650ab54ae2499353d663e197b91546bd5519da458f5daf859f0902a5c5"),
        "slot_joint_enc.npz" to DataInstaller.Spec(2110230L, "543ebe09b3506916ddf271b0abecc565323f8463ab83d825fa3b201c871da359"),
        "verifier.npz" to DataInstaller.Spec(1241779L, "6ccfe6e17dc792c38532a41a2cd0e7cd38b3b2a433089b3aad0725e1b6375304"),
        "verifier3.npz" to DataInstaller.Spec(1239556L, "e9c58da8a7e53908b5d87639a289ce515f4d214672d0835664f5a22d37854f85"),
        "verifier4.npz" to DataInstaller.Spec(1241797L, "20620ab74637db0e61943d7763f34e2b74a55c6320f648810d5dc51c452a0522"),
        "vocab40.gz" to DataInstaller.Spec(1652299L, "c45400fbe40da5543a270dee5fa502aa03b27e262d2d3e73870b493f6826ac54"),
    )
)
