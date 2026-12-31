// Adapted from Plezy v2.22.0 (GPL-3.0), modified for CovePlayer.
package com.coveplayer.app

import androidx.media3.common.C
import androidx.media3.extractor.Extractor
import androidx.media3.extractor.ExtractorInput
import androidx.media3.extractor.ExtractorOutput
import androidx.media3.extractor.PositionHolder
import androidx.media3.extractor.SeekMap
import androidx.media3.extractor.TrackOutput

/**
 * ExtractorOutput wrapper that intercepts video track creation
 * to insert DoviConvertingTrackOutput for DV processing.
 * Shared by DoviExtractorWrapper for both MP4 and MKV containers.
 */
class DoviExtractorOutputWrapper(
  private val delegate: ExtractorOutput,
  private val dvMode: DvConversionMode,
  private val emitLog: ((String, String, String) -> Unit)?,
  private val splitTrueHd: Boolean,
  private val onVideoTrackWrapped: (DoviConvertingTrackOutput) -> Unit
) : ExtractorOutput {
  private val trackOutputs = mutableListOf<BufferedTransformingTrackOutput>()

  fun resetTracks() {
    trackOutputs.forEach { it.resetBufferedData() }
  }

  override fun track(id: Int, type: Int): TrackOutput {
    val original = delegate.track(id, type)
    if (splitTrueHd && type == C.TRACK_TYPE_AUDIO) {
      return TrueHdTrackOutput(original).also { trackOutputs.add(it) }
    }
    if (type == C.TRACK_TYPE_VIDEO && dvMode != DvConversionMode.DISABLED) {
      return DoviConvertingTrackOutput(original, dvMode, emitLog).also {
        trackOutputs.add(it)
        onVideoTrackWrapped(it)
      }
    }
    return original
  }

  override fun endTracks() = delegate.endTracks()
  override fun seekMap(seekMap: SeekMap) = delegate.seekMap(seekMap)
}

/**
 * Extractor decorator for Mp4/FragmentedMp4 containers.
 * Wraps the video TrackOutput with DoviConvertingTrackOutput to perform
 * DV Profile 7 → 8.1 conversion via inline NAL processing.
 */
class DoviExtractorWrapper(
  private val delegate: Extractor,
  private val dvMode: DvConversionMode = DvConversionMode.HEVC_STRIP,
  private val emitLog: ((String, String, String) -> Unit)? = null,
  private val onTrack: ((DoviConvertingTrackOutput) -> Unit)? = null
) : Extractor {

  @Volatile var doviTrackOutput: DoviConvertingTrackOutput? = null
    private set
  private var outputWrapper: DoviExtractorOutputWrapper? = null

  override fun sniff(input: ExtractorInput): Boolean = delegate.sniff(input)

  override fun init(output: ExtractorOutput) {
    val mp4 = delegate is androidx.media3.extractor.mp4.Mp4Extractor ||
      delegate is androidx.media3.extractor.mp4.FragmentedMp4Extractor
    val wrapper = DoviExtractorOutputWrapper(output, dvMode, emitLog, mp4) {
      doviTrackOutput = it
      onTrack?.invoke(it)
    }
    outputWrapper = wrapper
    delegate.init(wrapper)
  }

  override fun read(input: ExtractorInput, seekPosition: PositionHolder): Int = delegate.read(input, seekPosition)

  override fun seek(position: Long, timeUs: Long) {
    outputWrapper?.resetTracks()
    delegate.seek(position, timeUs)
  }

  override fun release() = delegate.release()
}
