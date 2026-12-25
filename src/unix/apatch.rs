//! KernelPatch supercalls, the kernel interface behind APatch.
use anyhow::{Result, ensure};
use serde::Serialize;

/// AID_NOBODY. KernelPatch grants su and supercalls by UID, always including
/// 2000 (shell), and has no per-process equivalent of KSU_NO_NEW_PRIVS. Linux
/// no_new_privs does not stop a supercall either. The network worker therefore
/// needs a UID that package-based grants can never authorize.
pub const WORKER_UID: u32 = 9999;

// KernelPatch takes over truncate(2), number 45 on ARM64, where the libc crate
// does not define it for Android.
#[cfg(target_arch = "aarch64")]
const SUPERCALL: libc::c_long = 45;
#[cfg(not(target_arch = "aarch64"))]
const SUPERCALL: libc::c_long = libc::SYS_truncate;
const HELLO: libc::c_long = 0x1000;
const HELLO_MAGIC: libc::c_long = 0x1158_1158;
const KERNEL_PATCH_VERSION: libc::c_long = 0x1008;

#[derive(Serialize)]
pub struct Info {
    pub kernel_patch: String,
}

fn supercall(command: libc::c_long) -> libc::c_long {
    // This is truncate(2) unless KernelPatch handles it. KernelPatch ignores the
    // upper half of the command word; its sign bit makes an unhandled call a
    // negative length, which fails with EINVAL before any path lookup.
    let command = libc::c_long::MIN | (0x1158 << 16) | command;
    unsafe { libc::syscall(SUPERCALL, c"su".as_ptr(), command, 0, 0, 0, 0) }
}

/// Whether KernelPatch accepts supercalls, including SUPERCALL_SU, from the
/// current UID. Unauthorized callers cannot tell it from an unpatched kernel.
pub fn authorized() -> bool {
    supercall(HELLO) == HELLO_MAGIC
}

pub fn info() -> Result<Info> {
    let version = supercall(KERNEL_PATCH_VERSION);
    ensure!(version > 0, "KernelPatch version query failed");
    Ok(Info {
        kernel_patch: format!(
            "{}.{}.{}",
            version >> 16 & 0xff,
            version >> 8 & 0xff,
            version & 0xff
        ),
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn unhandled_supercall_never_reaches_a_file() {
        // Relative to the working directory, like the key passed by supercall().
        assert!(!authorized());
        assert_eq!(
            std::io::Error::last_os_error().raw_os_error(),
            Some(libc::EINVAL)
        );
        assert!(info().is_err());
    }
}
