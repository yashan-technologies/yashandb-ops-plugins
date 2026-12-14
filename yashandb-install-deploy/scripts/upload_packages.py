#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
YashanDB 安装包上传脚本
版本: 1.0
依据: YashanDB 官方知识库 MCP

功能: 使用 Paramiko SSH/SFTP 将本地安装包和脚本上传到远程服务器
来源: 设计文档 12.4.3 上传机制
"""
import os
import sys
import io
import json
import argparse
import shlex
import paramiko
import fnmatch

# 设置 UTF-8 编码，解决 Windows 中文乱码问题
sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding='utf-8')
sys.stderr = io.TextIOWrapper(sys.stderr.buffer, encoding='utf-8')

# 在 argparse 之前打印 sys.argv
print(f"[DEBUG] 导入后 argparse 前 sys.argv = {sys.argv}")


def normalize_arch(arch):
    if not arch:
        return None

    arch_map = {
        "x86": "x86",
        "x86_64": "x86",
        "amd64": "x86",
        "arm": "arm",
        "aarch64": "arm",
        "arm64": "arm"
    }

    return arch_map.get(arch.lower(), arch.lower())


def quote_remote_dir(remote_dir):
    return shlex.quote(remote_dir)


def restore_remote_dir_from_argv(raw_remote_dir):
    if not raw_remote_dir or os.name != 'nt':
        return raw_remote_dir

    temp_dir = os.environ.get('TMP', '')
    userprofile = os.environ.get('USERPROFILE', '')
    args_remote_normalized = raw_remote_dir.replace('/', '\\')
    if temp_dir and args_remote_normalized.startswith(temp_dir.replace('/', '\\')):
        pass
    elif userprofile and args_remote_normalized.startswith(userprofile.replace('/', '\\')):
        pass
    else:
        return raw_remote_dir

    for arg in sys.argv:
        if arg.startswith('--remote-dir='):
            return arg.split('=', 1)[1]

    for i, arg in enumerate(sys.argv):
        if arg == '--remote-dir' and i + 1 < len(sys.argv):
            return sys.argv[i + 1]

    return raw_remote_dir


def normalize_remote_dir(raw_remote_dir):
    if not raw_remote_dir:
        return raw_remote_dir

    raw_remote_dir = restore_remote_dir_from_argv(raw_remote_dir)
    temp_dir = os.environ.get('TMP', '')
    userprofile = os.environ.get('USERPROFILE', '')
    args_remote_normalized = raw_remote_dir.replace('/', '\\')

    if temp_dir and args_remote_normalized.startswith(temp_dir.replace('/', '\\')):
        return "/tmp/yashan_packages"
    if userprofile and args_remote_normalized.startswith(userprofile.replace('/', '\\')):
        return "/tmp/yashan_packages"
    return raw_remote_dir


def remote_path_join(*parts):
    result = "/".join(part.strip('/') for part in parts if part)
    return "/" + result if result else result


def ensure_remote_dir(sftp, remote_dir):
    if not remote_dir:
        return

    path = ''
    for segment in remote_dir.strip('/').split('/'):
        path = f'{path}/{segment}'
        try:
            sftp.stat(path)
        except IOError:
            try:
                sftp.mkdir(path)
            except IOError:
                pass


def upload_local_dir(sftp, local_dir, remote_dir):
    local_dir = os.path.abspath(local_dir)
    for root, dirs, files in os.walk(local_dir):
        rel_path = os.path.relpath(root, local_dir)
        if rel_path == '.':
            remote_root = remote_dir.rstrip('/')
        else:
            remote_root = remote_path_join(remote_dir, rel_path.replace(os.sep, '/'))

        ensure_remote_dir(sftp, remote_root)

        for fname in files:
            local_path = os.path.join(root, fname)
            remote_path = remote_path_join(remote_root, fname)
            print(f"[INFO] 上传: {os.path.relpath(local_path, local_dir)} -> {remote_path}...", end='', flush=True)
            sftp.put(local_path, remote_path)
            print(' 完成')


def build_include_patterns(product, normalized_arch):
    """Return list of glob patterns for given product and normalized arch."""
    patterns = []
    if product == 'ymp':
        if normalized_arch == 'arm':
            patterns = [
                'yashan-migrate-platform-*-linux-aarch64.zip',
                'yashandb-[0-9]*-linux-aarch64.tar.gz',
                'instantclient-basic-linux*arm64*.zip',
            ]
        else:
            patterns = [
                'yashan-migrate-platform-*-linux-x86-64.zip',
                'yashandb-[0-9]*-linux-x86_64.tar.gz',
                'instantclient-basic-linux*x64*.zip',
            ]
    elif product == 'ycm':
        if normalized_arch == 'arm':
            patterns = [
                'yashandb-cloud-manager-*-linux-aarch64.tar.gz',
            ]
        else:
            patterns = [
                'yashandb-cloud-manager-*-linux-x86_64.tar.gz',
            ]
    elif product == 'yashandb':
        if normalized_arch == 'arm':
            patterns = [
                'yashandb-[0-9]*-linux-aarch64.tar.gz',
            ]
        else:
            patterns = [
                'yashandb-[0-9]*-linux-x86_64.tar.gz',
            ]
    return patterns


def upload_packages_by_arch(host, port, user, password, arch, remote_dir, script_dir=None, product="yashandb", local_dir=None):
    """
    根据架构自动选择安装包目录并上传

    Args:
        host: 服务器 IP
        port: SSH 端口
        user: SSH 用户名
        password: SSH 密码
        arch: x86 或 arm
        remote_dir: 远程目标目录
        script_dir: 脚本目录路径（可选，用于上传脚本）
        product: 产品类型 (yashandb/ymp/ycm/custom)
        local_dir: 手动指定本地安装包目录

    Returns:
        bool: 上传是否成功
        str: 错误信息（如果有）
    """
    if local_dir:
        local_pkg_dir = os.path.abspath(local_dir)
    else:
        normalized_arch = normalize_arch(arch)
        if not normalized_arch:
            return False, "请指定 --arch 或 --local-dir"

        script_dir_path = os.path.dirname(os.path.abspath(__file__))
        packages_base = os.path.join(script_dir_path, "..", "packages")

        if product in ["ymp", "ycm"]:
            local_pkg_dir = os.path.join(packages_base, product, normalized_arch)
            if not os.path.exists(local_pkg_dir):
                local_pkg_dir = os.path.join(packages_base, normalized_arch)
        else:
            local_pkg_dir = os.path.join(packages_base, normalized_arch)

    print(f"[INFO] 产品: {product}")
    print(f"[INFO] 架构: {arch} -> 标准化: {normalize_arch(arch)}")
    print(f"[INFO] 选择安装包目录: {local_pkg_dir}")

    local_empty = False
    if not os.path.exists(local_pkg_dir):
        local_empty = True
    elif not os.listdir(local_pkg_dir):
        local_empty = True

    if local_empty:
        # 本地无安装包，先检查远程是否已有
        print(f"[INFO] 本地安装包目录为空或不存在: {local_pkg_dir}")
        print(f"[INFO] 检查远程是否已有安装包...")
        try:
            client = paramiko.SSHClient()
            client.set_missing_host_key_policy(paramiko.AutoAddPolicy())
            client.connect(host, port=port, username=user, password=password, timeout=30)
            sftp = client.open_sftp()
            try:
                remote_files = sftp.listdir(remote_dir)
            except IOError:
                remote_files = []

            normalized_arch_val = normalize_arch(arch)
            include_patterns = build_include_patterns(product, normalized_arch_val) if normalized_arch_val else []

            if include_patterns and remote_files:
                found = [f for f in remote_files if any(fnmatch.fnmatch(f, p) for p in include_patterns)]
                if found:
                    print(f"[INFO] 远程已存在以下安装包，跳过上传:")
                    for f in found:
                        print(f"[INFO]   - {f}")
                    # 仍需上传脚本（如果有）
                    if script_dir and os.path.exists(script_dir):
                        print(f"[INFO] 上传脚本目录: {script_dir}")
                        for fname in os.listdir(script_dir):
                            if fname.endswith('.sh'):
                                local_path = os.path.join(script_dir, fname)
                                remote_path = remote_path_join(remote_dir, fname)
                                print(f"[INFO] 上传脚本: {fname}...", end='', flush=True)
                                sftp.put(local_path, remote_path)
                                print(' 完成')
                    sftp.close()
                    client.close()
                    print("[INFO] 安装包上传成功（远程已有，跳过上传）")
                    return True, ""
                else:
                    sftp.close()
                    client.close()
                    return False, f"本地安装包目录为空且远程无匹配安装包: {local_pkg_dir}"
            else:
                sftp.close()
                client.close()
                return False, f"本地安装包目录为空且远程无匹配安装包: {local_pkg_dir}"
        except Exception as e:
            return False, f"本地安装包目录为空，检查远程失败: {e}"

    print(f"[INFO] 本地目录: {local_pkg_dir}")
    print(f"[INFO] 远程目录: {remote_dir}")
    print(f"[INFO] 服务器: {user}@{host}:{port}")

    try:
        client = paramiko.SSHClient()
        client.set_missing_host_key_policy(paramiko.AutoAddPolicy())
        client.connect(host, port=port, username=user, password=password, timeout=30)

        quoted_remote_dir = quote_remote_dir(remote_dir)
        stdin, stdout, stderr = client.exec_command(f'mkdir -p {quoted_remote_dir}')
        result = stdout.read().decode().strip()
        if result:
            print(f"[INFO] 创建目录: {result}")

        sftp = client.open_sftp()

        # determine include patterns for product/arch and filter files if patterns provided
        normalized_arch = normalize_arch(arch)
        include_patterns = build_include_patterns(product, normalized_arch)
        if include_patterns:
            # collect matching files under local_pkg_dir
            matched = []
            for root, dirs, files in os.walk(local_pkg_dir):
                for fname in files:
                    for pat in include_patterns:
                        if fnmatch.fnmatch(fname, pat):
                            matched.append(os.path.join(root, fname))
                            break

            if not matched:
                return False, f"未找到匹配 {product} 和 架构 {arch} 的安装包，模式: {include_patterns}"

            # 检查远程是否已有对应安装包，已有则跳过上传
            try:
                remote_files = sftp.listdir(remote_dir)
            except IOError:
                remote_files = []

            base = os.path.abspath(local_pkg_dir)
            already_exist = []
            need_upload = []
            for full in matched:
                rel = os.path.relpath(full, base)
                fname = os.path.basename(rel)
                if fname in remote_files:
                    already_exist.append(fname)
                else:
                    need_upload.append(full)

            if already_exist:
                print(f"[INFO] 远程已存在以下安装包，跳过上传:")
                for f in already_exist:
                    print(f"[INFO]   - {f}")

            if not need_upload:
                print(f"[INFO] 所有安装包已在远程，无需上传")
                # 仍需上传脚本（如果有）
                if script_dir and os.path.exists(script_dir):
                    print(f"[INFO] 上传脚本目录: {script_dir}")
                    for fname in os.listdir(script_dir):
                        if fname.endswith('.sh'):
                            local_path = os.path.join(script_dir, fname)
                            remote_path = remote_path_join(remote_dir, fname)
                            print(f"[INFO] 上传脚本: {fname}...", end='', flush=True)
                            sftp.put(local_path, remote_path)
                            print(' 完成')
                sftp.close()
                client.close()
                print("[INFO] 安装包上传成功（全部跳过）")
                return True, ""

            # 上传缺失的文件
            for full in need_upload:
                rel = os.path.relpath(full, base)
                remote_path = remote_path_join(remote_dir, rel.replace(os.sep, '/'))
                remote_root = os.path.dirname(remote_path)
                ensure_remote_dir(sftp, remote_root)
                print(f"[INFO] 上传: {rel} -> {remote_path}...", end='', flush=True)
                sftp.put(full, remote_path)
                print(' 完成')
        else:
            upload_local_dir(sftp, local_pkg_dir, remote_dir)

        if script_dir and os.path.exists(script_dir):
            print(f"[INFO] 上传脚本目录: {script_dir}")
            for fname in os.listdir(script_dir):
                if fname.endswith('.sh'):
                    local_path = os.path.join(script_dir, fname)
                    remote_path = remote_path_join(remote_dir, fname)
                    print(f"[INFO] 上传脚本: {fname}...", end='', flush=True)
                    sftp.put(local_path, remote_path)
                    print(' 完成')

        sftp.close()
        client.close()
        print("[INFO] 安装包上传成功")
        return True, ""

    except Exception as e:
        return False, f"上传失败: {str(e)}"


def verify_upload(host, port, user, password, remote_dir):
    """
    验证上传是否成功

    Args:
        host: 服务器 IP
        port: SSH 端口
        user: SSH 用户名
        password: SSH 密码
        remote_dir: 远程目标目录

    Returns:
        bool: 验证是否成功
    """
    try:
        client = paramiko.SSHClient()
        client.set_missing_host_key_policy(paramiko.AutoAddPolicy())
        client.connect(host, port=port, username=user, password=password, timeout=30)

        quoted_remote_dir = quote_remote_dir(remote_dir)
        stdin, stdout, stderr = client.exec_command(f'ls -la {quoted_remote_dir} 2>/dev/null | head -20')
        result = stdout.read().decode()

        sftp = client.open_sftp()
        files = sftp.listdir(remote_dir)
        print(f"[INFO] 远程目录 {remote_dir} 包含 {len(files)} 个文件:")
        for f in files:
            print(f"  - {f}")
        sftp.close()
        client.close()
        return True

    except Exception as e:
        print(f"[ERROR] 验证失败: {e}")
        return False


def main():
    parser = argparse.ArgumentParser(
        description="YashanDB 安装包上传脚本",
        add_help=False,
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""
示例:
  # 根据架构自动选择安装包上传（推荐方式）
  python upload_packages.py --host <IP> --port 22 --user root --password xxx --arch aarch64 --verify

  # 只上传脚本（用于环境检查）
  python upload_packages.py --host <IP> --port 22 --user root --password xxx --scripts-only --verify

  # 手动指定本地目录
  python upload_packages.py --host <IP> --port 22 --user root --password xxx --local-dir ./packages/x86 --verify

  # 使用配置文件
  python upload_packages.py --config /tmp/yashandb_install_config.json --verify

  # 使用 --yashandb 上传 YashanDB 安装包
  python upload_packages.py --host <IP> --user root --password xxx --yashandb --arch x86_64
        """
    )

    parser.add_argument("--host", type=str, help="服务器 IP 地址")
    parser.add_argument("--port", type=int, default=22, help="SSH 端口 (默认: 22)")
    parser.add_argument("--user", type=str, help="SSH 用户名")
    parser.add_argument("--password", type=str, help="SSH 密码")
    parser.add_argument("--local-dir", type=str, help="本地安装包目录（指定后直接使用，不自动选择）")
    parser.add_argument("--arch", type=str, choices=["x86", "arm", "x86_64", "aarch64"], help="服务器架构（自动选择对应安装包目录）")
    parser.add_argument("--remote-dir", type=str, default="/tmp/yashan_packages", help="远程目标目录")
    parser.add_argument("-h", "--help", action="help", help="显示此帮助信息并退出")
    parser.add_argument("--config", type=str, help="配置文件路径 (JSON 格式)")
    product_group = parser.add_mutually_exclusive_group()
    product_group.add_argument("--ycm", action="store_true", help="上传 YCM（Cloud Manager）安装包，配合 --arch 使用")
    product_group.add_argument("--ymp", action="store_true", help="上传 YMP（Migration Platform）安装包，配合 --arch 使用")
    product_group.add_argument("--yashandb", action="store_true", help="上传 YashanDB 安装包，配合 --arch 使用")
    parser.add_argument("--verify", action="store_true", help="上传后验证")
    parser.add_argument("--scripts-only", action="store_true", help="只上传脚本，不上传安装包")
    parser.add_argument("--check-remote", action="store_true", help="仅检查远程是否已有安装包，不上传")

    # 调试：打印原始命令行参数
    print(f"[DEBUG] sys.argv = {sys.argv}")

    # 如果通过环境变量传递了远程目录，优先使用
    remote_dir_env = os.environ.get('YAS_REMOTE_DIR', None)

    args = parser.parse_args()

    # 调试：argparse 解析后立即打印
    print(f"[DEBUG] 解析后 args.remote_dir = {repr(args.remote_dir)}")

    # 优先使用环境变量中的值（如果设置）
    if remote_dir_env:
        args.remote_dir = remote_dir_env
        print(f"[DEBUG] 使用环境变量 remote_dir = {repr(remote_dir_env)}")

    args.remote_dir = normalize_remote_dir(args.remote_dir)
    print(f"[DEBUG] 解析后并修复 args.remote_dir = {repr(args.remote_dir)}")

    # 如果指定了配置文件，从配置文件读取
    if args.config:
        if not os.path.exists(args.config):
            print(f"[ERROR] 配置文件不存在: {args.config}")
            sys.exit(1)
        with open(args.config, 'r', encoding='utf-8') as f:
            config = json.load(f)

        host = config.get("server_ip")
        port = config.get("ssh_port", 22)
        user = config.get("ssh_user")
        password = config.get("ssh_password")
        arch = config.get("arch")
        local_dir = config.get("local_pkg_dir")
        remote_dir = config.get("remote_pkg_dir", "/tmp/yashan_packages")
        scripts_only = config.get("scripts_only", False)

        if not all([host, user, password]):
            print("[ERROR] 配置文件必须包含 server_ip、ssh_user 和 ssh_password")
            sys.exit(1)
    else:
        # 使用命令行参数
        if not all([args.host, args.user, args.password]):
            print("[ERROR] 请提供服务器连接信息（--host, --user, --password）")
            parser.print_help()
            sys.exit(1)
        host = args.host
        port = args.port
        user = args.user
        password = args.password
        arch = args.arch
        local_dir = args.local_dir
        remote_dir = args.remote_dir
        scripts_only = args.scripts_only

    # 如果环境变量指定了 remote_dir，则优先使用它
    if remote_dir_env:
        remote_dir = remote_dir_env
        print(f"[DEBUG] 环境变量覆盖 remote_dir = {repr(remote_dir)}")

    remote_dir = normalize_remote_dir(remote_dir)
    print(f"[DEBUG] 最终 remote_dir = {repr(remote_dir)}")

    # 只上传脚本模式
    if scripts_only:
        script_dir = os.path.join(os.path.dirname(os.path.abspath(__file__)))
        print(f"[INFO] 只上传脚本模式")
        print(f"[INFO] 脚本目录: {script_dir}")

        try:
            client = paramiko.SSHClient()
            client.set_missing_host_key_policy(paramiko.AutoAddPolicy())
            client.connect(host, port=port, username=user, password=password, timeout=30)

            # 创建远程目录并检查
            quoted_remote_dir = quote_remote_dir(remote_dir)
            mkdir_cmd = f'mkdir -p {quoted_remote_dir}'
            print(f"[DEBUG] 执行命令: {mkdir_cmd}")
            stdin, stdout, stderr = client.exec_command(mkdir_cmd)
            exit_status = stdout.channel.recv_exit_status()
            print(f"[DEBUG] mkdir exit_status: {exit_status}")
            if exit_status != 0:
                err = stderr.read().decode().strip()
                print(f"[ERROR] mkdir failed: {err}")
                sys.exit(1)

            # 验证目录创建成功
            test_cmd = f'test -d {quoted_remote_dir} && echo "OK" || echo "FAIL"'
            stdin, stdout, stderr = client.exec_command(test_cmd)
            exit_status = stdout.channel.recv_exit_status()
            result = stdout.read().decode().strip()
            print(f"[DEBUG] test exit_status: {exit_status}, result: {result}")
            if "OK" not in result:
                print(f"[ERROR] 目录创建失败: {remote_dir}")
                sys.exit(1)
            print(f"[INFO] 目录创建成功: {remote_dir}")

            sftp = client.open_sftp()
            for fname in os.listdir(script_dir):
                if fname.endswith('.sh'):
                    local_path = os.path.join(script_dir, fname)
                    remote_path = remote_path_join(remote_dir, fname)
                    print(f"[INFO] 上传: {fname}...", end='', flush=True)
                    sftp.put(local_path, remote_path)
                    # 验证上传成功
                    try:
                        sftp.stat(remote_path)
                        print(' 完成')
                    except:
                        print(' 失败')
                        sys.exit(1)
                    # 设置脚本执行权限
                    sftp.chmod(remote_path, 0o755)
                    # 验证权限设置成功
                    stat = sftp.stat(remote_path)
                    if stat.st_mode & 0o111:
                        print(f"[INFO] 权限设置成功: {fname}")
                    else:
                        print(f"[ERROR] 权限设置失败: {fname}")
                        sys.exit(1)

            sftp.close()
            client.close()
            print("[INFO] 脚本上传完成!")

            if args.verify:
                verify_upload(host, port, user, password, remote_dir)

            sys.exit(0)

        except Exception as e:
            print(f"[ERROR] 脚本上传失败: {e}")
            sys.exit(1)

    # 根据架构自动选择安装包
    # 确定产品类型
    if args.ycm:
        product = "ycm"
    elif args.ymp:
        product = "ymp"
    elif args.yashandb:
        product = "yashandb"
    else:
        product = "yashandb"

    # 仅检查远程安装包模式
    if args.check_remote:
        try:
            client = paramiko.SSHClient()
            client.set_missing_host_key_policy(paramiko.AutoAddPolicy())
            client.connect(host, port=port, username=user, password=password, timeout=30)
            sftp = client.open_sftp()
            try:
                remote_files = sftp.listdir(remote_dir)
            except IOError:
                remote_files = []
            sftp.close()
            client.close()

            # 用 include patterns 检查远程是否已有匹配文件
            normalized_arch_val = normalize_arch(arch) if arch else None
            include_patterns = build_include_patterns(product, normalized_arch_val) if normalized_arch_val else []

            if include_patterns and remote_files:
                found = [f for f in remote_files if any(fnmatch.fnmatch(f, p) for p in include_patterns)]
                if found:
                    print(f"[INFO] 远程已存在安装包:")
                    for f in found:
                        print(f"[INFO]   - {f}")
                    print("[RESULT] REMOTE_HAS_PACKAGES=yes")
                    sys.exit(0)
                else:
                    print("[INFO] 远程无匹配安装包")
                    print("[RESULT] REMOTE_HAS_PACKAGES=no")
                    sys.exit(0)
            else:
                print(f"[INFO] 远程目录 {remote_dir} 包含 {len(remote_files)} 个文件")
                print("[RESULT] REMOTE_HAS_PACKAGES=unknown")
                sys.exit(0)
        except Exception as e:
            print(f"[ERROR] 远程检查失败: {e}")
            print("[RESULT] REMOTE_HAS_PACKAGES=error")
            sys.exit(1)

    if local_dir:
        success, error_msg = upload_packages_by_arch(
            host, port, user, password, arch, remote_dir,
            product=product, local_dir=local_dir
        )
    elif arch:
        success, error_msg = upload_packages_by_arch(
            host, port, user, password, arch, remote_dir, product=product
        )
    else:
        print("[ERROR] 请指定 --arch 或 --local-dir")
        parser.print_help()
        sys.exit(1)

    if success:
        print("[INFO] ==========================================")
        print(f"[INFO] {product.upper()} 安装包上传完成!")
        if arch:
            print(f"[INFO] 架构: {arch}")
        print("[INFO] ==========================================")

        if args.verify:
            if verify_upload(host, port, user, password, remote_dir):
                print("[INFO] 验证通过")
            else:
                print("[WARN] 验证失败，但上传已完成")

        sys.exit(0)
    else:
        print(f"[ERROR] 安装包上传失败: {error_msg}")
        sys.exit(1)


if __name__ == "__main__":
    main()
