import { fileIo } from '@kit.CoreFileKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { GlobalContext } from './GlobalContext';

/**
 * 文件管理工具类 — SDK 26 兼容版
 */
export class FileUtils {
  /**
   * 保存媒体文件到相册
   * @param sourceUri 源文件 URI
   * @param type 类型 'photo' | 'video'
   * @returns 保存后的 URI
   */
  public static async saveMediaToGallery(sourceUri: string, type: string): Promise<string> {
    try {
      const context = GlobalContext.getInstance().getContext() as Context;
      if (!context) {
        console.error('[FileUtils] Context 未初始化!');
        return '';
      }

      const helper = photoAccessHelper.getPhotoAccessHelper(context);
      const uri = await helper.createAsset(
        type === 'video' ? photoAccessHelper.PhotoType.VIDEO : photoAccessHelper.PhotoType.IMAGE,
        type === 'video' ? 'mp4' : 'jpg'
      );

      // 直接在文件描述符之间异步复制，避免整段视频读入内存
      const srcFile: fileIo.File = await fileIo.open(sourceUri, fileIo.OpenMode.READ_ONLY);
      try {
        const dstFile: fileIo.File = await fileIo.open(uri, fileIo.OpenMode.WRITE_ONLY);
        try {
          await fileIo.copyFile(srcFile.fd, dstFile.fd);
        } finally {
          await fileIo.close(dstFile);
        }
      } finally {
        await fileIo.close(srcFile);
      }

      console.info(`[FileUtils] ${type} 已保存: ${uri}`);
      return uri;
    } catch (err) {
      console.error(`[FileUtils] 保存${type}失败: ${JSON.stringify(err)}`);
      return '';
    }
  }

  /**
   * 保存 ArrayBuffer 为照片
   */
  public static async savePhotoBuffer(imageBuffer: ArrayBuffer, fileName?: string): Promise<string> {
    try {
      const context = GlobalContext.getInstance().getContext() as Context;
      if (!context) return '';

      const name = fileName || `IMG_${Date.now()}`;
      const helper = photoAccessHelper.getPhotoAccessHelper(context);
      const uri = await helper.createAsset(photoAccessHelper.PhotoType.IMAGE, 'jpg');

      const dstFile = fileIo.openSync(uri, fileIo.OpenMode.WRITE_ONLY);
      fileIo.writeSync(dstFile.fd, imageBuffer);
      fileIo.closeSync(dstFile);

      console.info(`[FileUtils] 照片已保存: ${uri}`);
      return uri;
    } catch (err) {
      console.error(`[FileUtils] 保存照片失败: ${JSON.stringify(err)}`);
      return '';
    }
  }
}
