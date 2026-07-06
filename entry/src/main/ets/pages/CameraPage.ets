import { promptAction } from '@kit.ArkUI';
import { display } from '@kit.ArkUI';
import { CameraViewModel } from '../camera/CameraViewModel';
import { CameraConstants } from '../camera/CameraConstants';
import { PermissionUtils } from '../utils/PermissionUtils';
import { GlobalContext } from '../utils/GlobalContext';
import { Context } from '@kit.AbilityKit';

// ─── 设计系统：仿 TestWifiSpeed 暗色赛博风格 ───
const DS = {
  bg: '#090B12',
  accent: '#00A3C7',
  accentGreen: '#00BD88',
  accentOrange: '#FF8C3D',
  accentPink: '#E8408A',
  accentPurple: '#8E20C4',
  recordingRed: '#FF3B30',
  glassLight: 'rgba(255,255,255,0.13)',
  glassMedium: 'rgba(255,255,255,0.06)',
  glassBorder: 'rgba(255,255,255,0.12)',
  whiteSecondary: 'rgba(255,255,255,0.62)',
  whiteTertiary: 'rgba(255,255,255,0.40)',
}

class FlashModeItem {
  mode: number;
  text: string;
  constructor(mode: number, text: string) { this.mode = mode; this.text = text; }
}

@Entry
@Component
struct CameraPage {
  @State isCameraReady: boolean = false;
  @State isRecording: boolean = false;
  @State recordingTimeText: string = '00:00';
  @State flashModeText: string = '关闭';
  @State zoomValue: number = CameraConstants.ZOOM_MIN;
  @State zoomText: string = '1.0x';
  @State hasMultipleCameras: boolean = false;
  @State timerDuration: number = 0;
  @State showTimerIndicator: boolean = false;
  @State timerCountdown: number = 0;
  @State aspectMode: number = CameraConstants.ASPECT_RATIO_4_3;
  @State previewAspectValue: number = 3 / 4;

  private xComponentController: XComponentController = new XComponentController();
  private cameraVM: CameraViewModel = new CameraViewModel();
  private surfaceId: string = '';
  private recordingTimerId: number = -1;
  private recordingSeconds: number = 0;
  private timerCountdownId: number = -1;
  private screenWidth: number = 0;
  private screenHeight: number = 0;
  private surfaceReady: boolean = false;
  private permissionsGranted: boolean = false;

  private flashModes: FlashModeItem[] = [
    new FlashModeItem(CameraConstants.FLASH_MODE_OFF, '关闭'),
    new FlashModeItem(CameraConstants.FLASH_MODE_AUTO, '自动'),
    new FlashModeItem(CameraConstants.FLASH_MODE_ON, '打开'),
    new FlashModeItem(CameraConstants.FLASH_MODE_TORCH, '手电'),
  ];
  private currentFlashIndex: number = 0;

  async aboutToAppear(): Promise<void> {
    this.cameraVM.setOnPhotoCapture((uri: string) => {
      promptAction.showToast({ message: '照片已保存' });
    });
    this.cameraVM.setOnError((error: string) => {
      promptAction.showToast({ message: error, duration: 2000 });
    });
    const displayInfo: display.Display = display.getDefaultDisplaySync();
    this.screenWidth = displayInfo.width;
    this.screenHeight = displayInfo.height;
    const context: Context | null = GlobalContext.getInstance().getContext() as Context | null;
    if (context) {
      this.cameraVM.initCamera(context);
      this.hasMultipleCameras = this.cameraVM.getCameraCount() > 1;
    }
    const hasPermission: boolean = await PermissionUtils.checkAllPermissions();
    if (!hasPermission) {
      const granted: boolean = await PermissionUtils.requestAllPermissions();
      if (!granted) {
        promptAction.showToast({ message: '需要相机和麦克风权限' });
        return;
      }
    }
    this.permissionsGranted = true;
    this.tryStartPreview();
  }

  private tryStartPreview(): void {
    if (this.isCameraReady) return;
    if (!this.surfaceReady) return;
    if (!this.permissionsGranted) return;
    if (!this.surfaceId) return;
    this.cameraVM.startPreview(this.surfaceId).then(() => {
      this.isCameraReady = true;
      console.info('[CameraPage] 相机就绪');
    }).catch((err: Error) => {
      console.error(`[CameraPage] 启动失败: ${err.message}`);
    });
  }

  async aboutToDisappear(): Promise<void> {
    this.clearRecordingTimer();
    this.clearTimerCountdown();
    await this.cameraVM.release();
  }

  // ─── 操作 (逻辑不变) ───

  private async onTakePhoto(): Promise<void> {
    if (!this.isCameraReady || this.isRecording) return;
    if (this.timerDuration > 0) {
      this.showTimerIndicator = true;
      this.timerCountdown = this.timerDuration;
      this.timerCountdownId = setInterval(() => {
        this.timerCountdown--;
        if (this.timerCountdown <= 0) {
          this.clearTimerCountdown();
          this.showTimerIndicator = false;
          this.cameraVM.takePhoto();
        }
      }, 1000);
      return;
    }
    await this.cameraVM.takePhoto();
  }

  private async onToggleRecording(): Promise<void> {
    if (!this.isCameraReady) return;
    if (this.isRecording) {
      this.isRecording = false;
      this.clearRecordingTimer();
      await this.cameraVM.stopRecording();
    } else {
      this.isRecording = true;
      this.recordingSeconds = 0;
      this.recordingTimeText = '00:00';
      this.startRecordingTimer();
      await this.cameraVM.startRecording();
    }
  }

  private async onSwitchCamera(): Promise<void> {
    if (!this.isCameraReady || this.isRecording) return;
    this.isCameraReady = false;
    const msg: string = await this.cameraVM.switchCamera(this.surfaceId);
    promptAction.showToast({ message: msg });
    this.isCameraReady = true;
  }

  private async onFlashModeChange(): Promise<void> {
    this.currentFlashIndex = (this.currentFlashIndex + 1) % this.flashModes.length;
    const item: FlashModeItem = this.flashModes[this.currentFlashIndex];
    this.flashModeText = item.text;
    await this.cameraVM.setFlashMode(item.mode);
  }

  private async onZoomChange(value: number): Promise<void> {
    this.zoomValue = value;
    this.zoomText = `${value.toFixed(1)}x`;
    await this.cameraVM.setZoom(value);
  }

  private onTimerToggle(): void {
    const durations: number[] = CameraConstants.TIMER_DURATIONS;
    const currentIdx: number = durations.indexOf(this.timerDuration);
    const nextIdx: number = (currentIdx + 1) % durations.length;
    this.timerDuration = durations[nextIdx];
    const msg: string = this.timerDuration === 0 ? '定时拍照: 关闭' : `定时拍照: ${this.timerDuration}s`;
    promptAction.showToast({ message: msg });
  }

  private async onAspectRatioChange(ratio: number): Promise<void> {
    if (ratio === this.aspectMode) return;
    this.aspectMode = ratio;
    if (ratio === CameraConstants.ASPECT_RATIO_FULL) {
      this.previewAspectValue = this.screenWidth / this.screenHeight;
    } else if (ratio === CameraConstants.ASPECT_RATIO_4_3) {
      this.previewAspectValue = 3 / 4;
    } else {
      this.previewAspectValue = 1.0;
    }
    promptAction.showToast({ message: `画幅: ${CameraConstants.ASPECT_RATIO_LABELS[ratio]}` });
    if (this.surfaceId) {
      this.isCameraReady = false;
      await this.cameraVM.setAspectRatio(ratio, this.surfaceId);
      this.isCameraReady = true;
    }
  }

  private startRecordingTimer(): void {
    this.recordingTimerId = setInterval(() => {
      this.recordingSeconds++;
      const min: string = Math.floor(this.recordingSeconds / 60).toString().padStart(2, '0');
      const sec: string = (this.recordingSeconds % 60).toString().padStart(2, '0');
      this.recordingTimeText = `${min}:${sec}`;
    }, 1000);
  }
  private clearRecordingTimer(): void { if (this.recordingTimerId !== -1) { clearInterval(this.recordingTimerId); this.recordingTimerId = -1; } }
  private clearTimerCountdown(): void { if (this.timerCountdownId !== -1) { clearInterval(this.timerCountdownId); this.timerCountdownId = -1; } }

  // ─── UI: 仿 TestWifiSpeed 暗色赛博风格 ───

  build() {
    Stack() {
      // ═══ 相机预览 ═══
      XComponent({
        id: 'cameraPreview',
        type: XComponentType.SURFACE,
        controller: this.xComponentController,
        libraryname: 'camera'
      })
        .width('100%')
        .aspectRatio(this.previewAspectValue)
        .backgroundColor(DS.bg)
        .onLoad(() => {
          this.surfaceId = this.xComponentController.getXComponentSurfaceId();
          this.surfaceReady = true;
          console.info(`[CameraPage] XComponent loaded, surfaceId: ${this.surfaceId}`);
          this.tryStartPreview();
        })
        .onDestroy(() => { console.info('[CameraPage] XComponent destroyed'); })

      // ═══ 背景渐变叠加层 ═══
      Column()
        .width('100%').height('100%')
        .linearGradient({
          direction: GradientDirection.LeftTop,
          colors: [
            [DS.accent, 0.0],
            ['#00A3C7', 0.24],
            ['rgba(142,32,196,0.14)', 0.50],
            ['transparent', 1.0]
          ]
        })
        .hitTestBehavior(HitTestMode.None)

      Column()
        .width('100%').height('100%')
        .linearGradient({
          direction: GradientDirection.RightBottom,
          colors: [
            ['transparent', 0.0],
            ['rgba(237,114,0,0.08)', 1.0]
          ]
        })
        .hitTestBehavior(HitTestMode.None)

      // ═══ 顶部工具栏 — 玻璃胶囊 ═══
      Column() {
        Row() {
          // 闪光灯
          Button() { this.glassChip(this.flashIcon(), this.flashModeText) }
            .backgroundColor(Color.Transparent)
            .onClick(() => this.onFlashModeChange())

          Blank()

          // 录像指示器
          if (this.isRecording) {
            Row() {
              Circle({ width: 7, height: 7 }).fill(DS.recordingRed)
              Text(this.recordingTimeText)
                .fontSize(14).fontColor(Color.White).fontWeight(FontWeight.Bold)
                .fontFamily('monospace')
                .margin({ left: 5 })
            }
            .padding({ left: 12, right: 12, top: 5, bottom: 5 })
            .borderRadius(16)
            .backgroundColor(DS.glassLight)
            .border({ width: 1, color: 'rgba(255,59,48,0.35)', radius: 16 })
          }

          Blank()

          // 定时
          Button() {
            this.glassChip('⏱', this.timerDuration === 0 ? '定时' : `${this.timerDuration}s`)
          }
          .backgroundColor(Color.Transparent)
          .onClick(() => this.onTimerToggle())

          // 切换摄像头
          if (this.hasMultipleCameras) {
            Button() {
              this.glassChip('🔄', '切换')
            }
            .backgroundColor(Color.Transparent)
            .onClick(() => this.onSwitchCamera())
          }
        }
        .width('100%').padding({ left: 14, right: 14 }).justifyContent(FlexAlign.SpaceBetween)
      }
      .position({ x: 0, y: 0 }).width('100%').padding({ top: 44 })

      // ═══ 画幅选择器 — 玻璃药丸 ═══
      Row({ space: 8 }) {
        ForEach(CameraConstants.ASPECT_RATIO_LABELS, (label: string, idx: number) => {
          Text(label)
            .fontSize(12)
            .fontColor(this.aspectMode === idx ? Color.White : DS.whiteSecondary)
            .fontWeight(this.aspectMode === idx ? FontWeight.Bold : FontWeight.Normal)
            .padding({ left: 14, right: 14, top: 6, bottom: 6 })
            .borderRadius(16)
            .backgroundColor(this.aspectMode === idx ? DS.accent : DS.glassMedium)
            .border({
              width: this.aspectMode === idx ? 0 : 1,
              color: DS.glassBorder,
              radius: 16
            })
            .onClick(() => this.onAspectRatioChange(idx))
        }, (label: string, idx: number) => `${label}-${idx}`)
      }
      .position({ x: '50%', y: 90 })
      .translate({ x: '-50%' })

      // ═══ 定时倒计时遮罩 ═══
      if (this.showTimerIndicator) {
        Column() {
          Text(`${this.timerCountdown}`)
            .fontSize(80)
            .fontColor(Color.White)
            .fontWeight(FontWeight.Bold)
            .fontFamily('monospace')
        }
        .width('100%').height('100%')
        .justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
        .backgroundColor('rgba(9,11,18,0.88)')
      }

      // ═══ 底部控制栏 ═══
      Column() {
        // 变焦滑块
        Row() {
          Text('W')
            .fontSize(11).fontColor(DS.whiteTertiary).fontWeight(FontWeight.Bold)
            .opacity(0.6)
          Slider({
            value: this.zoomValue,
            min: CameraConstants.ZOOM_MIN,
            max: CameraConstants.ZOOM_MAX,
            step: CameraConstants.ZOOM_STEP,
            style: SliderStyle.OutSet,
          })
            .width('72%')
            .blockColor(Color.White)
            .trackColor('rgba(255,255,255,0.12)')
            .selectedColor(DS.accent)
            .blockSize({ width: 22, height: 22 })
            .onChange((value: number) => this.onZoomChange(value))
          Text('T')
            .fontSize(11).fontColor(DS.whiteTertiary).fontWeight(FontWeight.Bold)
            .opacity(0.6)
        }
        .width('100%').justifyContent(FlexAlign.Center).margin({ bottom: 14 })

        // 快门按键行 — 玻璃面板
        Row() {
          // 左侧：占位
          Row().width(48).height(48)

          Blank()

          // 中央快门 — 玻璃底座 + 渐变快门
          Stack() {
            // 玻璃面板底座
            Circle()
              .width(86).height(86)
              .fill(DS.glassLight)
              .border({ width: 1, color: DS.glassBorder, radius: 43 })

            // 快门按钮本体
            Button() {
              if (this.isRecording) {
                Rect()
                  .width(24).height(24)
                  .fill(Color.White)
                  .borderRadius(5)
              } else {
                Circle()
                  .width(62).height(62)
                  .fill(Color.White)
              }
            }
            .width(this.isRecording ? 68 : 80)
            .height(this.isRecording ? 68 : 80)
            .borderRadius(this.isRecording ? 12 : 40)
            .backgroundColor(this.isRecording ? DS.recordingRed : Color.Transparent)
            .border(
              this.isRecording
                ? { width: 0, color: Color.Transparent, radius: 12 }
                : { width: 3, color: Color.White, radius: 40 }
            )
            .onClick(() => {
              if (this.isRecording) { this.onToggleRecording(); }
              else { this.onTakePhoto(); }
            })
            .gesture(
              LongPressGesture({ repeat: false, duration: 500 })
                .onAction(() => { if (!this.isRecording) this.onToggleRecording(); })
                .onActionEnd(() => { if (this.isRecording) this.onToggleRecording(); })
            )
          }

          Blank()

          // 右侧：占位
          Row().width(48).height(48)
        }
        .width('100%').justifyContent(FlexAlign.SpaceAround).alignItems(VerticalAlign.Center)

        // 提示文字
        Text(this.isRecording ? '● 录像中' : '点击拍照  ·  长按录像')
          .fontSize(12)
          .fontColor(this.isRecording ? DS.recordingRed : DS.whiteTertiary)
          .fontWeight(this.isRecording ? FontWeight.Bold : FontWeight.Normal)
          .margin({ top: 12, bottom: 8 })
          .opacity(0.7)
      }
      .position({ x: 0, y: '100%' }).translate({ x: 0, y: -210 }).width('100%')

      // ═══ 加载/启动画面 ═══
      if (!this.isCameraReady) {
        Column() {
          LoadingProgress()
            .width(42).height(42)
            .color(DS.accent)
          Text('启动相机...')
            .fontSize(14)
            .fontColor(DS.whiteSecondary)
            .fontWeight(FontWeight.Medium)
            .margin({ top: 16 })
        }
        .width('100%').height('100%')
        .justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
        .backgroundColor(DS.bg)
        .linearGradient({
          direction: GradientDirection.Top,
          colors: [
            [DS.accent, 0.0],
            ['rgba(0,163,199,0.18)', 0.4],
            ['rgba(142,32,196,0.08)', 0.8],
            [DS.bg, 1.0]
          ]
        })
      }
    }
    .width('100%').height('100%').backgroundColor(DS.bg)
  }

  // ─── 辅助方法 ───

  /**
   * 玻璃胶囊 — 仿 TestWifiSpeed 面板风格
   */
  @Builder
  glassChip(icon: string, text: string) {
    Row() {
      Text(icon).fontSize(13)
      Text(text).fontSize(12).fontColor(Color.White).margin({ left: 4 })
    }
    .padding({ left: 10, right: 10, top: 5, bottom: 5 })
    .borderRadius(16)
    .backgroundColor(DS.glassMedium)
    .border({ width: 1, color: DS.glassBorder, radius: 16 })
  }

  private flashIcon(): string {
    switch (this.flashModes[this.currentFlashIndex].mode) {
      case CameraConstants.FLASH_MODE_ON: return '⚡';
      case CameraConstants.FLASH_MODE_AUTO: return '✨';
      case CameraConstants.FLASH_MODE_TORCH: return '🔦';
      default: return '◌';
    }
  }
}
