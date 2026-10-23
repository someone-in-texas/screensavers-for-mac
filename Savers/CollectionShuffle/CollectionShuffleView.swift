import ScreenSaver
@objc(CollectionShuffleView)
final class CollectionShuffleView:SceneSaverView {
    @objc(initWithFrame:isPreview:)
    init?(frame:NSRect,isPreview:Bool) {super.init(frame:frame,isPreview:isPreview,kind:.collectionShuffle)}
    required init?(coder:NSCoder) {nil}
}
