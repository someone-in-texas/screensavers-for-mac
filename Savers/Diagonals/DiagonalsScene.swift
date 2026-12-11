import AppKit
import Metal
import QuartzCore

struct DiagonalUniforms {
    var viewport: SIMD4<Float> // width, height, active time, seed
    var geometry: SIMD4<Float> // mode, count, angle, width
    var shape: SIMD4<Float> // variation, curvature, frequency, softness
    var surface: SIMD4<Float> // material, texture, grain, glow
    var color: SIMD4<Float> // saturation, brightness, journey, palette count
    var motif: SIMD4<Float> // pattern, size, spacing, opacity
    var motion: SIMD4<Float> // mode, direction, reduced motion, unused
    var background: SIMD4<Float>
    var c0: SIMD4<Float>; var c1: SIMD4<Float>; var c2: SIMD4<Float>
    var c3: SIMD4<Float>; var c4: SIMD4<Float>; var c5: SIMD4<Float>
    init(_ s: DiagonalsSettings, size: CGSize, time: Double) {
        func index<T: CaseIterable & Equatable>(_ value: T) -> Float { Float(Array(T.allCases).firstIndex(of:value)!) }
        func rgba(_ c: RGB) -> SIMD4<Float> {SIMD4(Float(c.r),Float(c.g),Float(c.b),1)}
        viewport = SIMD4(Float(size.width),Float(size.height),Float(time),Float(s.seed % 10000))
        geometry = SIMD4(index(s.geometry),Float(s.count),Float(s.angle * .pi/180),Float(s.width))
        shape = SIMD4(Float(s.variation),Float(s.curvature),Float(s.frequency),Float(s.softness))
        surface = SIMD4(index(s.material),Float(s.texture),Float(s.grain),Float(s.glow))
        color = SIMD4(Float(s.saturation),Float(s.brightness),Float(s.colorCycle),Float(s.colors.count))
        motif = SIMD4(index(s.pattern),Float(s.patternSize),Float(s.patternSpacing),Float(s.patternOpacity))
        motion = SIMD4(index(s.motion),s.reverse ? -1:1,s.reducedMotion ? 1:0,0)
        background = rgba(s.background)
        let colors=s.colors;c0=rgba(colors[0]);c1=rgba(colors[1]);c2=rgba(colors[2%colors.count]);c3=rgba(colors[3%colors.count]);c4=rgba(colors[4%colors.count]);c5=rgba(colors[5%colors.count])
    }
}

final class DiagonalsScene: SaverScene, WallpaperSource {
    private(set) var settings = DiagonalsSettings()
    private var clock = MotionClock()
    private var running = false
    private static let sharedRenderer = DiagonalRenderer()
    private var renderer: DiagonalRenderer?
    private var metalLayer: CAMetalLayer?
    private var lastFrame: (CGSize,Double)?
    private var fallbackBuffer: CGContext?
    var elapsed: Double {clock.elapsed}
    func wallpaperCheckpoint() -> WallpaperCheckpoint? {
        let state = DiagonalWallpaperState(settings: settings, elapsed: elapsed)
        guard state.isValid, let data = try? JSONEncoder().encode(state) else { return nil }
        return WallpaperCheckpoint(kind: SaverKind.diagonals.rawValue, state: data)
    }
    func start() {running=true;clock.pause()}
    func stop() {running=false;clock.pause();metalLayer?.removeFromSuperlayer();metalLayer=nil;renderer=nil;lastFrame=nil;fallbackBuffer=nil}
    func apply(_ settings: SaverSettings) { self.settings=settings.diagonals.sanitized();lastFrame=nil }
    private func advance(_ time: Double) {
        if running {clock.step(now:time,speed:settings.motion == .still ? 0:settings.speed * (settings.reducedMotion ? 0.15:1),maximumStep:0.1)}
    }
    private func engine() -> DiagonalRenderer? {
        if renderer == nil {renderer=Self.sharedRenderer};return renderer
    }
    func updateLayer(_ layer: CALayer, size: CGSize, time: Double, date: Date) -> Bool {
        advance(time)
        return present(layer, size: size, elapsed: clock.elapsed)
    }
    /// Explicit active time supports immutable handoff playback without starting
    /// a second scene clock or advancing the saver during snapshot generation.
    func present(_ layer: CALayer, size: CGSize, elapsed: Double) -> Bool {
        guard size.width>0,size.height>0 else {return true}
        guard let engine=engine() else {
            let pixels=Mercator.renderSize(size)
            if fallbackBuffer?.width != Int(pixels.width) || fallbackBuffer?.height != Int(pixels.height) {fallbackBuffer=bitmap(width:Int(pixels.width),height:Int(pixels.height))}
            if let fallbackBuffer {render(in:fallbackBuffer,size:pixels,elapsed:elapsed);layer.contents=fallbackBuffer.makeImage()}
            return true
        }
        let metal: CAMetalLayer
        if let existing=metalLayer {metal=existing} else {
            metal=CAMetalLayer();metal.device=engine.device;metal.pixelFormat = .bgra8Unorm
            metal.framebufferOnly=true;metal.isOpaque=true;metal.maximumDrawableCount=3
            metal.colorspace=CGColorSpace(name:CGColorSpace.sRGB);metalLayer=metal
        }
        if metal.superlayer !== layer {metal.removeFromSuperlayer();layer.addSublayer(metal);lastFrame=nil}
        metal.frame=CGRect(origin:.zero,size:size);metal.contentsScale=max(1,layer.contentsScale)
        let pixels=Self.renderSize(size,scale:metal.contentsScale)
        if metal.drawableSize != pixels {metal.drawableSize=pixels;lastFrame=nil}
        if let lastFrame,lastFrame.0 == pixels,lastFrame.1 == elapsed {return true}
        if engine.present(metal,uniforms:DiagonalUniforms(settings,size:pixels,time:elapsed)) {lastFrame=(pixels,elapsed)}
        return true
    }
    static func renderSize(_ size:CGSize,scale:CGFloat) -> CGSize {
        let factor=min(max(1,scale),4096/max(1,max(size.width,size.height)))
        return CGSize(width:max(1,floor(size.width*factor)),height:max(1,floor(size.height*factor)))
    }
    func draw(in context: CGContext,size:CGSize,time:Double,date:Date) {
        advance(time)
        render(in:context,size:size,elapsed:clock.elapsed)
    }
    func render(in context: CGContext, size: CGSize, elapsed: Double) {
        if let image=engine()?.image(uniforms:DiagonalUniforms(settings,size:Self.renderSize(size,scale:1),time:elapsed)) {
            context.draw(image,in:CGRect(origin:.zero,size:size))
        } else {
            // A device/library failure still leaves an intentional offline composition.
            context.setFillColor(settings.background.color.cgColor);context.fill(CGRect(origin:.zero,size:size))
            context.saveGState();context.translateBy(x:size.width/2,y:size.height/2);context.rotate(by:settings.angle * .pi/180)
            let extent=hypot(size.width,size.height),pitch=extent/settings.count
            for i in -40...40 {context.setFillColor(settings.colors[(i+42)%settings.colors.count].color.cgColor);context.fill(CGRect(x:CGFloat(i)*pitch,y:-extent,width:pitch*settings.width,height:extent*2))}
            context.restoreGState()
        }
    }
    func configuration(store: SettingsStore,changed:@escaping(SaverSettings)->Void) -> SaverConfiguration? {DiagonalsConfiguration(store:store,changed:changed)}
}

final class DiagonalRenderer {
    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let available = DispatchSemaphore(value:3)
    init?() {
        guard let device=MTLCreateSystemDefaultDevice(),let queue=device.makeCommandQueue() else {return nil}
        do {
            let library=try device.makeLibrary(source:Self.shader,options:nil)
            let descriptor=MTLRenderPipelineDescriptor();descriptor.vertexFunction=library.makeFunction(name:"diagonalVertex");descriptor.fragmentFunction=library.makeFunction(name:"diagonalFragment");descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
            self.pipeline=try device.makeRenderPipelineState(descriptor:descriptor);self.device=device;self.queue=queue
        } catch {NSLog("Diagonals shader unavailable: %@",String(describing:error));return nil}
    }
    private func encode(_ command:MTLCommandBuffer,texture:MTLTexture,uniforms:DiagonalUniforms) -> Bool {
        let pass=MTLRenderPassDescriptor();pass.colorAttachments[0].texture=texture;pass.colorAttachments[0].loadAction = .dontCare;pass.colorAttachments[0].storeAction = .store
        guard let encoder=command.makeRenderCommandEncoder(descriptor:pass) else {return false}
        encoder.setRenderPipelineState(pipeline);var u=uniforms;encoder.setFragmentBytes(&u,length:MemoryLayout<DiagonalUniforms>.stride,index:0)
        encoder.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3);encoder.endEncoding();return true
    }
    func present(_ layer:CAMetalLayer,uniforms:DiagonalUniforms) -> Bool {
        guard available.wait(timeout:.now()) == .success else {return false}
        guard let drawable=layer.nextDrawable(),let command=queue.makeCommandBuffer(),encode(command,texture:drawable.texture,uniforms:uniforms) else {available.signal();return false}
        let semaphore=available;command.addCompletedHandler {_ in semaphore.signal()};command.present(drawable);command.commit();return true
    }
    func image(uniforms:DiagonalUniforms) -> CGImage? {
        let width=Int(uniforms.viewport.x),height=Int(uniforms.viewport.y)
        guard width>0,height>0,width<=4096,height<=4096 else {return nil}
        let descriptor=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:width,height:height,mipmapped:false)
        descriptor.usage = [.renderTarget];descriptor.storageMode = .shared
        guard let texture=device.makeTexture(descriptor:descriptor),let command=queue.makeCommandBuffer(),encode(command,texture:texture,uniforms:uniforms) else {return nil}
        command.commit();command.waitUntilCompleted();guard command.status == .completed else {return nil}
        var data=Data(count:width*height*4)
        data.withUnsafeMutableBytes {texture.getBytes($0.baseAddress!,bytesPerRow:width*4,from:MTLRegionMake2D(0,0,width,height),mipmapLevel:0)}
        guard let provider=CGDataProvider(data:data as CFData) else {return nil}
        return CGImage(width:width,height:height,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:width*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedFirst.rawValue).union(.byteOrder32Little),provider:provider,decode:nil,shouldInterpolate:true,intent:.defaultIntent)
    }
    private static let shader = #"""
#include <metal_stdlib>
using namespace metal;
struct U {float4 viewport,geometry,shape,surface,color,motif,motion,background,c0,c1,c2,c3,c4,c5;};
vertex float4 diagonalVertex(uint id [[vertex_id]]) {return float4(id==1?3.0:-1.0,id==2?3.0:-1.0,0,1);}
float hash(float2 p) {return fract(sin(dot(p,float2(127.1,311.7)))*43758.5453);}
float motifShape(float2 p,int mode) {
    float r=length(p),a=atan2(p.y,p.x);
    if(mode==1) {p.y=-p.y+0.18;float h=p.x*p.x+p.y*p.y-0.18;return h*h*h-p.x*p.x*p.y*p.y*p.y;}
    if(mode==2) return r-(0.38+0.14*cos(5*a));
    if(mode==3) {p.y=-p.y+0.15;return min(max(abs(p.x)*0.7-p.y*0.5,p.y-0.25),length(p-float2(0,0.25))-0.23);}
    if(mode==4) return abs(p.x)+abs(p.y)-0.52;
    if(mode==5) return abs(r-0.35)-0.045;
    if(mode==6) return r-0.2;
    if(mode==7) return max(abs(p.x)*0.866+p.y*0.5,-p.y)-0.25;
    if(mode==8) return max(abs(p.x),abs(p.y))-0.32;
    if(mode==9) return min(max(abs(p.x)-0.1,abs(p.y)-0.4),max(abs(p.y)-0.1,abs(p.x)-0.4));
    if(mode==10) return max(r-0.4,-(length(p-float2(0.18,0.10))-0.35));
    if(mode==11) return r-(0.32+0.11*cos(6*a));
    if(mode==12) return abs(p.y-0.2*sin(p.x*9))-0.05;
    if(mode==13) return abs(p.y-abs(fract(p.x*2)*2-1)*0.4+0.2)-0.05;
    if(mode==14) return abs(p.y-abs(p.x)+0.2)-0.06;
    if(mode==15) return max(abs(p.x)-0.3,abs(p.y)-0.06);
    return min(abs(r-0.3)-0.04,max(abs(p.x+0.25)-0.04,abs(p.y)-0.4));
}
fragment float4 diagonalFragment(float4 frag [[position]],constant U &u [[buffer(0)]]) {
    float2 res=u.viewport.xy;
    float2 pos=(frag.xy-res*0.5)/min(res.x,res.y);
    int material=int(u.surface.x),mode=int(u.geometry.x),motion=int(u.motion.x);
    if(material==3||mode==7) pos=floor(pos*170)/170;
    float angle=u.geometry.z;
    float2 p=float2(cos(angle)*pos.x+sin(angle)*pos.y,-sin(angle)*pos.x+cos(angle)*pos.y);
    float t=u.viewport.z*u.motion.y;
    float phase=(motion==0||motion==4)?t*0.045:0;
    float travel=(motion==1)?t*0.06:0;
    float waveTime=(motion==3||motion==5)?t*0.16:0;
    float wave=sin((p.y+travel)*u.shape.z*3.8+waveTime)*u.shape.y*0.17;
    wave+=sin((p.y+travel)*u.shape.z*1.7-waveTime*0.6+1.3)*u.shape.y*0.09;
    if(mode==0||mode==1||mode==2||mode==3||mode==6||mode==11) wave=0;
    if(mode==5) wave=(sin(p.y*2.1+waveTime)+0.32*cos(p.y*4.2+0.5))*u.shape.y*0.3;
    if(mode==7) wave=floor(wave*36)/36;
    float x=(p.x+wave+phase)*u.geometry.y;
    if(motion==2) x*=1+0.025*sin(t*0.3);
    if(mode==10) x+=0.24*sin(p.y*3.0+t*0.12)*sin(p.y*1.1-t*0.1);
    float band=floor(x),local=fract(x)-0.5;
    float variation=u.shape.x*sin(band*2.094+u.viewport.w)*0.13;
    float halfWidth=u.geometry.w*0.5+variation;
    if(mode==3) halfWidth*=0.72+0.25*sin(band*2.094+1);
    float aa=max(fwidth(x),0.001);
    float coverage=1-smoothstep(halfWidth-aa,halfWidth+aa+u.shape.w*0.035,abs(local));
    float motifVisibility=coverage;
    float3 colors[6]={u.c0.rgb,u.c1.rgb,u.c2.rgb,u.c3.rgb,u.c4.rgb,u.c5.rgb};
    float journey=(motion==6?0.10:u.color.z*0.08)*t;
    float ci=band+journey;
    int a=int(floor(ci))%int(u.color.w);if(a<0)a+=int(u.color.w);
    int b=(a+1)%int(u.color.w);
    float blend=fract(ci);blend=blend*blend*(3-2*blend);
    // Interpolate linear light to keep saturated transitions from turning muddy.
    float3 color=pow(mix(pow(colors[a],float3(2.2)),pow(colors[b],float3(2.2)),blend),float3(1.0/2.2));
    float light=dot(color,float3(0.2126,0.7152,0.0722));color=mix(float3(light),color,u.color.x)*u.color.y;
    float edge=exp(-abs(abs(local)-halfWidth)*24);
    float longitudinal=0.5+0.5*sin((p.y+travel)*2.4+band*0.8);
    float2 tex=pos*min(res.x,res.y);
    float grain=hash(floor(tex)+u.viewport.w)-0.5;
    float surface=u.surface.y;
    if(material==0) {color*=0.42+0.27*longitudinal;color+=pow(max(0.0,1-abs(local)*1.6),2.0)*u.surface.w*0.12;}
    if(material==1) color=mix(color,float3(1,0.94,0.85),0.13*(1-local*2));
    if(material==2) {
        float fibers=(p.y+travel)*700;float detail=1-smoothstep(1.0,3.0,fwidth(fibers));float threads=sin(fibers)*sin(local*80)*detail;
        float stitch=pow(max(0.0,sin((p.y+travel)*210)),12.0)*exp(-abs(abs(local)-halfWidth+0.05)*95);
        color*=1+surface*(threads*0.13+grain*0.14);color+=stitch*surface*0.22;
    }
    if(material==3) {
        int2 cell=int2(floor(tex/4));int bayer[16]={0,8,2,10,12,4,14,6,3,11,1,9,15,7,13,5};
        float threshold=float(bayer[(cell.y&3)*4+(cell.x&3)])/16.0;
        color=floor(color*16+threshold*0.35)/16;
    }
    if(material==4) {
        float2 screen=p*min(res.x,res.y)/6;
        float dotInk=1-smoothstep(0.20,0.34,length(fract(screen)-0.5));
        color=mix(color,u.background.rgb,(dotInk*0.24+grain*0.10)*surface);
    }
    if(material==5) {color*=1-0.18*exp(-max(0.0,local+halfWidth)*24);color+=grain*surface*0.035;}
    if(material==6) {color*=0.7+0.3*longitudinal;color*=1-edge*0.65;}
    if(material==7) {color*=0.5+edge*0.8;color+=edge*0.15;}
    if(material==8) {float sheen=pow(0.5+0.5*cos(local*3.8+(p.y+travel)*1.3+sin(band)*0.7),2.0);color*=0.88+0.10*sheen;color+=sheen*surface*0.06;}
    if(material==10) color+=pow(max(0.0,1-abs(local+0.12)*2.5),8.0)*surface*0.23;
    if(material==11) color*=0.65+0.2*longitudinal;
    if(mode==6) {
        float crossX=(p.y+travel)*u.geometry.y;
        float crossBand=floor(crossX),crossLocal=fract(crossX)-0.5;
        float crossCoverage=1-smoothstep(0.46-aa,0.46+aa,abs(crossLocal));
        float over=step(0.5,fract((band+crossBand)*0.5));
        int k=(int(crossBand)%int(u.color.w)+int(u.color.w))%int(u.color.w);
        float3 crossColor=colors[k]*(0.84+0.12*cos(crossLocal*5));
        if(material==2) crossColor*=1+surface*0.10*sin(p.x*700)*sin(crossLocal*80)*(1-smoothstep(1.0,3.0,fwidth(p.x*700)));
        float3 under=mix(crossColor,color,coverage);
        float3 overColor=mix(color,crossColor,crossCoverage);
        color=mix(under,overColor,over);
        color*=1-0.10*exp(-abs(abs(crossLocal)-0.46)*35)*coverage*(1-over);
        motifVisibility*=1-crossCoverage*over;
        coverage=max(coverage,crossCoverage);
    }
    if(mode==11) {float seams=smoothstep(0.01,0.025,abs(fract(p.y*u.geometry.y*0.65)-0.5));color*=0.86+0.14*seams;}
    if(int(u.motif.x)>0) {
        float along=(fract((p.y+travel)*u.geometry.y/u.motif.z+0.5*float(a%2))-0.5)*u.motif.z;
        float2 m=float2(local,along)/max(0.1,u.motif.y);
        float d=motifShape(m,int(u.motif.x));float aaMotif=max(0.0001,fwidth(d)*0.75);float ink=(1-smoothstep(-aaMotif,aaMotif,d))*motifVisibility;
        ink*=1-smoothstep(halfWidth-0.07,halfWidth,abs(local));
        color=mix(color,mix(color,float3(0.98,0.93,0.82),0.65),ink*u.motif.w);
    }
    color+=grain*u.surface.z*0.035;
    float3 background=u.background.rgb;
    if(material==0||material==7) background+=colors[a]*exp(-max(0.0,abs(local)-halfWidth)*13)*u.surface.w*0.22;
    return float4(clamp(mix(background,color,coverage),0.0,1.0),1);
}
"""#
}
