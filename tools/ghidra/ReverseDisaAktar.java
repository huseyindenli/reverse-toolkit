// Programdaki işlevleri reverse kanıtı olarak metne aktarır (Ghidra headless).
//
// Biçim (UTF-8, sekmeyle ayrılmış): bir "reverse-ghidra-export/1" satırı, PROGRAM
// satırı, sonra her işlev için FUNC, INSN ve C satırları, en sonda SON satırı:
// işlev sayısı ve önceki bütün baytların SHA-256 özeti.  Adresler bölüm başına
// görelidir.  C satırları decompiler yorumudur, özgün kaynak değildir.
//@category reverse
import ghidra.app.decompiler.DecompInterface;
import ghidra.app.decompiler.DecompileResults;
import ghidra.app.script.GhidraScript;
import ghidra.framework.Application;
import ghidra.program.model.address.Address;
import ghidra.program.model.listing.Function;
import ghidra.program.model.listing.Instruction;
import ghidra.program.model.mem.MemoryBlock;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardOpenOption;
import java.security.MessageDigest;
import java.util.HexFormat;

public class ReverseDisaAktar extends GhidraScript {
    @Override
    protected void run() throws Exception {
        Path target = Path.of(getScriptArgs()[0]);
        DecompInterface decompiler = new DecompInterface();
        if (!decompiler.openProgram(currentProgram)) {
            throw new IllegalStateException("decompiler: " + decompiler.getLastMessage());
        }
        try {
            StringBuilder out = new StringBuilder();
            out.append("reverse-ghidra-export/1\t" + Application.getApplicationVersion() + "\n");
            out.append("PROGRAM\t" + currentProgram.getName() + "\t"
                + currentProgram.getExecutableSHA256() + "\t"
                + currentProgram.getLanguageID() + "\n");
            int count = 0;
            for (Function f : currentProgram.getFunctionManager().getFunctions(true)) {
                MemoryBlock block = currentProgram.getMemory().getBlock(f.getEntryPoint());
                if (f.isExternal() || block == null || !block.isInitialized()
                        || !block.isExecute()) {
                    continue;
                }
                count++;
                Address base = block.getStart();
                out.append("FUNC\t" + f.getName() + "\t" + block.getName() + "\t"
                    + Long.toHexString(f.getEntryPoint().subtract(base)) + "\t"
                    + f.getBody().getNumAddresses() + "\n");
                for (Instruction i : currentProgram.getListing()
                        .getInstructions(f.getBody(), true)) {
                    StringBuilder hex = new StringBuilder();
                    for (byte b : i.getBytes()) {
                        hex.append(String.format("%02x", b & 0xff));
                    }
                    out.append("INSN\t" + Long.toHexString(i.getAddress().subtract(base))
                        + "\t" + hex + "\t" + i + "\n");
                }
                DecompileResults r = decompiler.decompileFunction(f, 60, monitor);
                if (!r.decompileCompleted()) {
                    throw new IllegalStateException(f.getName() + ": " + r.getErrorMessage());
                }
                for (String line : r.getDecompiledFunction().getC().split("\r?\n")) {
                    if (!line.isBlank()) {
                        out.append("C\t" + line + "\n");
                    }
                }
            }
            byte[] digest = MessageDigest.getInstance("SHA-256")
                .digest(out.toString().getBytes(StandardCharsets.UTF_8));
            out.append("SON\t" + count + "\t" + HexFormat.of().formatHex(digest) + "\n");
            Files.writeString(target, out, StandardCharsets.UTF_8, StandardOpenOption.CREATE_NEW);
        } finally {
            decompiler.dispose();
        }
    }
}
