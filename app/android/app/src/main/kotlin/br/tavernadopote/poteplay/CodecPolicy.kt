package br.tavernadopote.poteplay

import android.os.Build
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.mediacodec.MediaCodecInfo
import androidx.media3.exoplayer.mediacodec.MediaCodecSelector

/**
 * Sistema inteligente de codecs do aparelho.
 *
 * A ordem é sempre do decoder mais próximo do silício para o
 * mais genérico:
 *
 * 1. hardware do fabricante do SoC/TV (vendor conhecido);
 * 2. hardware vendor desconhecido;
 * 3. hardware de plataforma;
 * 4. vendor não-software sem flag de hardware confiável
 *    (aparelhos antigos, antes da API 29);
 * 5. plataforma não-software;
 * 6. software do vendor;
 * 7. software da plataforma (`c2.android.*`/`OMX.google.*`).
 *
 * O FFmpeg do pacote NÃO participa desta lista. Ele fica no
 * renderer de extensão atrás do MediaCodec inteiro
 * (`EXTENSION_RENDERER_MODE_ON`): só é escolhido quando o
 * aparelho não oferece decoder MediaCodec para a faixa.
 *
 * Nome nunca vence flag: um componente vendor marcado
 * `softwareOnly` continua software. O nome serve para
 * reconhecer a família do SoC e para desempatar aparelhos
 * antigos, onde hw/sw/vendor são aproximações.
 */
@OptIn(UnstableApi::class)
internal object CodecPolicy {
    // Famílias de SoC/TV vistas em Android TV, Google TV,
    // Fire TV e boxes. OMX.* é a geração OpenMAX; c2.* é
    // Codec 2.0. A lista é só desempate/reconhecimento: um
    // vendor novo continua entrando pela flag `vendor`.
    private val vendorFamilies = listOf(
        listOf("omx.ms.", "c2.ms.", "omx.mstar.", "c2.mstar."), // MStar/TCL
        listOf("omx.mtk.", "c2.mtk."), // MediaTek
        listOf("omx.amlogic.", "c2.amlogic."), // Amlogic
        listOf("omx.rk.", "c2.rk.", "omx.rockchip.", "c2.rockchip."),
        listOf("omx.qcom.", "c2.qti.", "omx.qti."), // Qualcomm
        listOf("omx.exynos.", "c2.exynos."), // Samsung
        listOf("omx.hisi.", "c2.hisi.", "omx.hisilicon.", "c2.hisilicon."),
        listOf("omx.nvidia.", "c2.nvidia."),
        listOf("omx.intel.", "c2.intel."),
        listOf("omx.broadcom.", "c2.broadcom.", "omx.brcm.", "c2.brcm."),
        listOf("omx.realtek.", "c2.realtek.", "omx.rtk.", "c2.rtk."),
        listOf("omx.novatek.", "c2.novatek."),
        listOf("omx.sprd.", "c2.sprd.", "omx.unisoc.", "c2.unisoc."),
        listOf("omx.tcl.", "c2.tcl."),
        listOf("omx.skyworth.", "c2.skyworth."),
        listOf("omx.cvte.", "c2.cvte."),
        listOf("omx.mediatek.", "c2.mediatek."),
        listOf("omx.google.", "c2.google.") // Tensor: hardware, não AOSP
    )

    private val platformSoftwarePrefixes = listOf(
        "c2.android.",
        "omx.google.",
        "c2.androidx."
    )

    fun selector(weakTv: Boolean): MediaCodecSelector =
        MediaCodecSelector { mimeType, secure, tunneling ->
            order(
                MediaCodecSelector.DEFAULT
                    .getDecoderInfos(mimeType, secure, tunneling),
                mimeType = mimeType,
                weakTv = weakTv,
                secure = secure,
                tunneling = tunneling
            )
        }

    fun order(
        infos: List<MediaCodecInfo>,
        mimeType: String,
        weakTv: Boolean,
        secure: Boolean,
        tunneling: Boolean
    ): List<MediaCodecInfo> {
        val deduped = dedupeAliases(infos)
        val eligible = if (weakTv && MimeTypes.isVideo(mimeType)) {
            // TV fraca nunca decodifica vídeo por CPU. Sem
            // hardware, a lista volta vazia, o renderer se
            // declara sem suporte e a fila desce de fonte:
            // falhar nomeado é melhor que travar/reiniciar.
            deduped.filter { !isSoftware(it) }
        } else {
            deduped
        }
        return eligible
            .withIndex()
            .sortedWith(
                compareBy<IndexedValue<MediaCodecInfo>> {
                    tier(it.value)
                }.thenBy {
                    variantPenalty(it.value, secure, tunneling)
                }.thenBy {
                    canonicalPenalty(it.value)
                }.thenBy { it.index }
            )
            .map { it.value }
    }

    /** Menor é melhor; ver ordem no cabeçalho. */
    fun tier(info: MediaCodecInfo): Int {
        val knownVendor = vendorFamily(info.name) != null &&
            !isPlatformSoftwareName(info.name)
        return when {
            isSoftware(info) && (info.vendor || knownVendor) -> 5
            isSoftware(info) -> 6
            info.hardwareAccelerated && (info.vendor || knownVendor) &&
                knownVendor -> 0
            info.hardwareAccelerated && info.vendor -> 1
            info.hardwareAccelerated -> 2
            info.vendor || knownVendor -> 3
            else -> 4
        }
    }

    fun isSoftware(info: MediaCodecInfo): Boolean =
        info.softwareOnly || isPlatformSoftwareName(info.name)

    fun isPlatformSoftwareName(name: String): Boolean {
        val lower = name.lowercase()
        // c2.google.* é o bloco de mídia do Tensor em alguns
        // aparelhos; OMX.google.* é software AOSP legado.
        if (lower.startsWith("c2.google.")) return false
        return platformSoftwarePrefixes.any { lower.startsWith(it) }
    }

    fun vendorFamily(name: String): Int? {
        val lower = name.lowercase()
        val index = vendorFamilies.indexOfFirst { family ->
            family.any { lower.startsWith(it) }
        }
        return index.takeIf { it >= 0 }
    }

    fun routeLabel(info: MediaCodecInfo): String = when (tier(info)) {
        0, 1 -> "hardware do fabricante"
        2 -> "hardware da plataforma"
        3 -> "fabricante (hardware provável)"
        4 -> "plataforma"
        5 -> "software do fabricante"
        else -> "software da plataforma"
    }

    /**
     * OMX e c2 do mesmo SoC costumam ser alias do mesmo
     * decoder. Tentar os dois no fallback recria o mesmo
     * componente e gasta RAM/tempo na TV fraca. Mantém o
     * nome canônico da geração do aparelho: c2 da API 29
     * em diante, OMX antes disso. Variantes secure/tunneled
     * não são alias da normal e ficam.
     */
    private fun dedupeAliases(
        infos: List<MediaCodecInfo>
    ): List<MediaCodecInfo> {
        val seen = mutableSetOf<String>()
        val out = mutableListOf<MediaCodecInfo>()
        val ordered = infos.sortedBy { canonicalPenalty(it) }
        for (info in ordered) {
            val family = vendorFamily(info.name)
            val key = if (family == null) {
                "name:${info.name.lowercase()}"
            } else {
                val lower = info.name.lowercase()
                val variant = when {
                    lower.contains("secure") -> "secure"
                    lower.contains("tunneled") ||
                        lower.contains("tunneling") -> "tunneled"
                    lower.contains("low_latency") ||
                        lower.contains("low-latency") -> "low-latency"
                    else -> "normal"
                }
                "family:$family:${info.mimeType.lowercase()}:" +
                    "${aliasToken(info.name)}:$variant:" +
                    "${info.hardwareAccelerated}:${info.softwareOnly}"
            }
            if (seen.add(key)) out.add(info)
        }
        // Preserva a ordem original entre os sobreviventes;
        // a ordenação por tier acontece depois.
        val kept = out.toSet()
        return infos.filter { it in kept }
    }

    private fun aliasToken(name: String): String {
        val tokens = name.lowercase()
            .split('.', '_', '-')
            .filter {
                it.isNotEmpty() && it !in setOf(
                    "omx", "c2", "video", "audio", "decoder", "dec",
                    "ms", "mstar", "mtk", "amlogic", "rk", "rockchip",
                    "qcom", "qti", "exynos", "hisi", "hisilicon",
                    "nvidia", "intel", "broadcom", "brcm", "realtek",
                    "rtk", "novatek", "sprd", "unisoc", "tcl",
                    "skyworth", "cvte", "mediatek", "google"
                )
            }
        return tokens.joinToString(".").ifEmpty { name.lowercase() }
    }

    private fun canonicalPenalty(info: MediaCodecInfo): Int {
        val lower = info.name.lowercase()
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            if (lower.startsWith("c2.")) 0 else 1
        } else {
            if (lower.startsWith("omx.")) 0 else 1
        }
    }

    private fun variantPenalty(
        info: MediaCodecInfo,
        secure: Boolean,
        tunneling: Boolean
    ): Int {
        val lower = info.name.lowercase()
        var penalty = 0
        val secureVariant = lower.contains("secure")
        val tunneledVariant = lower.contains("tunneled") ||
            lower.contains("tunneling")
        // Variante especializada só na frente quando pedida.
        // Sem pedido, ela costuma ter caminho de apresentação
        // mais restrito e fica atrás da normal do mesmo tier.
        if (secureVariant && !secure) penalty += 2
        if (tunneledVariant && !tunneling) penalty += 2
        if (lower.contains("low_latency") ||
            lower.contains("low-latency")
        ) {
            // Latência mínima é pra chamada/jogo; em filme ela
            // pode reduzir buffers internos sem benefício.
            penalty += 1
        }
        return penalty
    }
}
