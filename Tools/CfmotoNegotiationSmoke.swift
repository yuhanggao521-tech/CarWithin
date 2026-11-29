import Foundation

func cfmotoNegotiationSmoke() throws {
    try runRT5Tests()
    func body(_ width: UInt16, _ height: UInt16, _ fps: UInt32 = 30, _ codec: UInt32 = 2) -> Data {
        var data = Data(); data.appendLE(width); data.appendLE(height); data.appendLE(fps); data.appendLE(codec); return data
    }
    let five = try PxcConnection.validatedMediaSize(body(800, 386))
    precondition(five.width == 800 && five.height == 386 && five.fps == 30)
    let zeroFive = try PxcConnection.captureConfiguration(body(800, 386, 0))
    precondition(zeroFive.size.fps == 25 && zeroFive.size.height == 386)
    let six = try PxcConnection.validatedMediaSize(body(1024, 515))
    precondition(six.width == 1024 && six.height == 516)
    let zero = try PxcConnection.captureConfiguration(body(1024, 515, 0))
    precondition(zero.size.fps == 30 && zero.size.height == 516)
    let otherEncoder = try PxcConnection.captureConfiguration(body(1024, 515, 30, 1))
    precondition(otherEncoder.encoder == 1)
    let defaultEncoder = try PxcConnection.captureConfiguration(body(800, 386, 30, 0))
    precondition(defaultEncoder.encoder == 2)
    let short = try PxcConnection.captureConfiguration(Data(body(800, 386).prefix(4)))
    precondition(short.size.width == 800 && short.size.height == 386 && short.size.fps == 25 && short.encoder == 2)
    let unusualFPS = try PxcConnection.captureConfiguration(body(800, 386, UInt32.max))
    precondition(unusualFPS.size.fps == 25)
    for invalid in [Data(), Data([0, 4, 0]), body(0, 480), body(65535, 480), body(800, 0)] {
        do { _ = try PxcConnection.validatedMediaSize(invalid); fatalError("Accepted invalid PXC media configuration") }
        catch TailingError.protocolFailure { }
    }
    print("PASS: 春风媒体配置长度、尺寸、默认帧率、短配置、编码字段兼容与尺寸安全边界")
}

func zeehoAE6SizeSmoke() throws {
    for height in [480, 488] {
        let size = try Zeeho62MediaSize.negotiate(width: 1024, height: height)
        precondition(size == .standard)
    }
    let ae6 = try Zeeho62MediaSize.negotiate(width: 1024, height: 484)
    precondition(ae6.width == 1024 && ae6.height == 484)
    for (width, height) in [(1024, 515), (1024, 483), (800, 484), (0, 484)] {
        do { _ = try Zeeho62MediaSize.negotiate(width: width, height: height); fatalError("Unsupported legacy size accepted") }
        catch TailingError.protocolFailure { }
    }
    print("PASS: AE6 native 1024×484; old 480/488 mapping; spring/odd sizes isolated")
}

func runRT5Tests() throws {
    let identity: [String: Any] = ["HUID": "ZSJ_TEST", "channel": 21325, "flavor": 65554]
    precondition(PxcConnection.isCycloneRT5(identity))
    precondition(!PxcConnection.isCycloneRT5(["HUID":"OTHER", "channel":21325,"flavor":65554]))
    precondition(!PxcConnection.isCycloneRT5(["HUID":"ZSJ_TEST", "channel":1,"flavor":65554]))
    let hudCommands: [(UInt32, UInt32)] = [(0x10040, 0x10041), (0x10050, 0x10051)]
    for (request, response) in hudCommands {
        let body = try TailingProtocol.json(["maxNaviIcon": 16, "supportFunction":128])
        let input = TailingProtocol.Control(command:request, identifier:42,payload:body)
        let ack = try PxcConnection.cycloneHUDReply(input)!
        precondition(ack.count == 16 && ack.uint32LE(0) == response && ack.uint32LE(4) == 16 &&
            ack.uint32LE(8) == (response ^ 16) && ack.uint32LE(12) == 0)
    }
    let ignore = try PxcConnection.cycloneHUDReply(.init(command:0x10041,identifier:0,payload:Data()))
    precondition(ignore == nil)
    let other = try PxcConnection.cycloneHUDReply(.init(command:0x103e0,identifier:0,payload:Data()))
    precondition(other == nil)
    let gps = try PxcConnection.cycloneOptionalServiceReply(.init(command: 0x10430, identifier: 42, payload: Data()))!
    precondition(gps.uint32LE(0) == 0x10431 && gps.uint32LE(12) == 0)
    let location = try TailingProtocol.object(Data(gps.dropFirst(16)))
    precondition(location["status"] as? Bool == false)
    let notifications = try TailingProtocol.json(["enabled": 1])
    let notificationAck = try PxcConnection.cycloneOptionalServiceReply(.init(command: 0x10740, identifier: 42, payload: notifications))!
    precondition(notificationAck.count == 16 && notificationAck.uint32LE(0) == 0x10741 && notificationAck.uint32LE(12) == 0)
    let v = PxcConnection.mediaVersionPayload(cyclone:true)
    precondition(v == Data([0x8a,0x13,0,0,1,0,0,0]))
    precondition(PxcConnection.mediaVersionPayload(cyclone:false).uint32LE(0)==3)
    let normal = PxcConnection.captureReplyPayload(encoder:2,width:800,height:480,extensionFlag:0,cyclone:true)
    let extended = PxcConnection.captureReplyPayload(encoder:2,width:800,height:480,extensionFlag:1,cyclone:true)
    let old = PxcConnection.captureReplyPayload(encoder:2,width:800,height:480,extensionFlag:0,cyclone:false)
    precondition(normal.count==8 && normal.uint32LE(0)==2 && normal.uint16LE(4)==800 && normal.uint16LE(6)==480)
    precondition(extended == normal + Data([1]))
    precondition(old == normal + Data([0]))
    print("PASS: RT5 identity scope, HUD ACK/disable, no ACK loops, version and capture payload, non-RT5 unchanged")
}
