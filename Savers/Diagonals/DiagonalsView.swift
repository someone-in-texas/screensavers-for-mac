import ScreenSaver
@objc(DiagonalsView)
final class DiagonalsView: SceneSaverView {
    @objc(initWithFrame:isPreview:)
    init?(frame:NSRect,isPreview:Bool) {super.init(frame:frame,isPreview:isPreview,kind:.diagonals)}
    required init?(coder:NSCoder) {nil}
}
