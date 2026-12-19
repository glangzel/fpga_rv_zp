package vexriscv.demo

import spinal.core._
import spinal.lib._
import vexriscv.plugin._
import vexriscv.{VexRiscv, VexRiscvConfig, plugin}

/**
 * Tang Primer 20K (GW2A-18) × Zephyr RTOS 向け VexRiscv ジェネレータ
 *
 * 仕様 (docs/memory_map.md 準拠):
 *   - ISA: RV32IM + Zicsr (M-mode CSR: mstatus, mtvec, mepc, mcause, mie, mip, mscratch)
 *   - Reset Vector: 0x0000_0000 (ROM)
 *   - Bus: iBusWishbone / dBusWishbone (32-bit Wishbone)
 *   - Interrupts: timerInterrupt, externalInterrupt, softwareInterrupt
 *
 * 生成手順:
 *   cp GenGowinZephyr.scala <VexRiscv>/src/main/scala/vexriscv/demo/
 *   cd <VexRiscv> && sbt "runMain vexriscv.demo.GenGowinZephyr"
 *   cp VexRiscv.v <this_repo>/hw/ip/VexRiscv.v
 */
object GenGowinZephyr extends App {
  val cpuConfig = VexRiscvConfig(
    plugins = List(
      new IBusSimplePlugin(
        resetVector = 0x00000000L,
        cmdForkOnSecondStage = false,
        cmdForkPersistence = false,
        prediction = NONE,
        catchAccessFault = false,
        compressedGen = false
      ),
      new DBusSimplePlugin(
        catchAddressMisaligned = true,
        catchAccessFault = false
      ),
      new CsrPlugin(
        CsrPluginConfig.small(mtvecInit = 0x00000000L).copy(
          mtvecAccess = CsrAccess.READ_WRITE,
          mscratchGen = true,
          mcycleAccess = CsrAccess.READ_ONLY,
          minstretAccess = CsrAccess.NONE,
          ecallGen = true,
          ebreakGen = true,
          wfiGenAsWait = false,
          wfiGenAsNop = true
        )
      ),
      new DecoderSimplePlugin(
        catchIllegalInstruction = true
      ),
      new RegFilePlugin(
        regFileReadyKind = plugin.SYNC,
        zeroBoot = true
      ),
      new IntAluPlugin,
      new SrcPlugin(
        separatedAddSub = false,
        executeInsertion = false
      ),
      new FullBarrelShifterPlugin,
      new MulPlugin,
      new DivPlugin,
      new HazardSimplePlugin(
        bypassExecute = true,
        bypassMemory = true,
        bypassWriteBack = true,
        bypassWriteBackBuffer = true,
        pessimisticUseSrc = false,
        pessimisticWriteRegFile = false,
        pessimisticAddressMatch = false
      ),
      new BranchPlugin(
        earlyBranch = false,
        catchAddressMisaligned = false
      ),
      new YamlPlugin("VexRiscv.yaml")
    )
  )

  SpinalVerilog {
    val cpu = new VexRiscv(cpuConfig)
    cpu.rework {
      for (plugin <- cpuConfig.plugins) plugin match {
        case plugin: IBusSimplePlugin =>
          plugin.iBus.setAsDirectionLess()
          master(plugin.iBus.toWishbone()).setName("iBusWishbone")
        case plugin: DBusSimplePlugin =>
          plugin.dBus.setAsDirectionLess()
          master(plugin.dBus.toWishbone()).setName("dBusWishbone")
        case _ =>
      }
    }
    cpu
  }
}
