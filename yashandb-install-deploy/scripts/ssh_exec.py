#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
SSH远程执行脚本
用于在远程Linux服务器上执行命令
"""
import argparse
import logging
import re
import sys
import io

import paramiko

# 设置 UTF-8 编码，解决 Windows 中文乱码问题
sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding='utf-8')
sys.stderr = io.TextIOWrapper(sys.stderr.buffer, encoding='utf-8')

logging.basicConfig(level=logging.INFO, format='%(levelname)s: %(message)s')
logger = logging.getLogger(__name__)


def remove_emoji(text):
    """移除 emoji 字符。"""
    emoji_pattern = re.compile("["
        u"\U0001F600-\U0001F64F"
        u"\U0001F300-\U0001F5FF"
        u"\U0001F680-\U0001F6FF"
        u"\U0001F1E0-\U0001F1FF"
        u"\U00002702-\U000027B0"
        u"\U000024C2-\U0001F251"
        "]+", flags=re.UNICODE)
    return emoji_pattern.sub(r'', text)


def load_shell_config(config_file):
    """
    从 shell 变量配置文件读取 SSH 配置
    支持解析 KEY="value" / KEY='value' / KEY=value 格式
    支持的变量名：TARGET_HOST, SERVER_IP, SSH_USER, SSH_PASSWORD, SSH_PORT
    """
    config = {
        'host': '',
        'user': '',
        'password': '',
        'port': 22
    }

    if not config_file:
        return config

    try:
        with open(config_file, 'r', encoding='utf-8') as f:
            for line in f:
                line = line.strip()
                # 忽略空行和注释
                if not line or line.startswith('#'):
                    continue

                # 解析 KEY="value" 或 KEY='value' 或 KEY=value
                match = re.match(r'^(\w+)=["\']?([^"\']*)["\']?$', line)
                if not match:
                    continue

                key = match.group(1)
                value = match.group(2)

                # 变量名映射
                if key in ['TARGET_HOST', 'SERVER_IP']:
                    config['host'] = value
                elif key == 'SSH_USER':
                    config['user'] = value
                elif key == 'SSH_PASSWORD':
                    config['password'] = value
                elif key == 'SSH_PORT':
                    try:
                        config['port'] = int(value)
                    except ValueError:
                        pass
    except FileNotFoundError:
        logger.warning(f"配置文件不存在: {config_file}")
    except Exception as e:
        logger.warning(f"配置文件解析失败: {e}")

    return config


def ssh_exec(host, port, user, password, command, timeout=30):
    """通过 SSH 在远程服务器上执行命令，并返回退出码。"""
    client = None
    try:
        client = paramiko.SSHClient()
        client.load_system_host_keys()
        client.set_missing_host_key_policy(paramiko.AutoAddPolicy())

        logger.info(f"连接服务器 {host}:{port}...")
        client.connect(host, port=port, username=user, password=password, timeout=timeout)

        logger.info(f"执行命令: {command}")
        stdin, stdout, stderr = client.exec_command(command)

        output = stdout.read().decode('utf-8', errors='replace')
        error = stderr.read().decode('utf-8', errors='replace')

        output = remove_emoji(output)
        error = remove_emoji(error)

        if output:
            print(output, end='')
        if error:
            print(error, file=sys.stderr, end='')

        return stdout.channel.recv_exit_status()

    except paramiko.AuthenticationException as auth_err:
        logger.error(f"认证失败: {auth_err}")
        return 1
    except paramiko.SSHException as ssh_err:
        logger.error(f"SSH 错误: {ssh_err}")
        return 1
    except OSError as os_err:
        logger.error(f"网络或连接错误: {os_err}")
        return 1
    except Exception as exc:
        logger.error(f"执行失败: {exc}")
        return 1
    finally:
        if client:
            client.close()


def parse_args():
    parser = argparse.ArgumentParser(
        description="通过 SSH 在远程服务器上执行命令",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""
示例:
  # 方式1: 命令行直接指定参数
  python ssh_exec.py --host <database-host> --port 22 --user root --password xxx --command "uname -a"
  python ssh_exec.py --host <database-host> --user root --password xxx -- ls -la /tmp

  # 方式2: 从配置文件读取参数
  python ssh_exec.py --config-file ymp_install_config.sh --command "uname -a"
  python ssh_exec.py --config-file ycm_install_config.sh --command "ls /tmp"

  # 方式3: 配置文件 + 部分命令行覆盖
  python ssh_exec.py --config-file ycm_install_config.sh --password "NewPass2026" --command "ls /tmp"
"""
    )

    parser.add_argument('--host', help='远程服务器地址')
    parser.add_argument('--port', type=int, default=22, help='SSH 端口，默认 22')
    parser.add_argument('--user', help='SSH 登录用户名')
    parser.add_argument('--password', help='SSH 登录密码')
    parser.add_argument('--config-file', help='配置文件路径，从配置文件读取 SSH 参数')
    parser.add_argument('--command', help='远程执行命令字符串')
    parser.add_argument('--timeout', type=int, default=30, help='SSH 连接超时时间（秒）')
    parser.add_argument('args', nargs=argparse.REMAINDER, help='命令及参数，若不使用 --command 可直接跟在后面')

    return parser.parse_args()


def main():
    args = parse_args()

    # 1. 从配置文件加载 SSH 配置
    file_config = {'host': '', 'user': '', 'password': '', 'port': 22}
    if args.config_file:
        file_config = load_shell_config(args.config_file)
        logger.info(f"从配置文件加载: {args.config_file}")

    # 2. 合并配置（命令行参数优先）
    host = args.host if args.host else file_config['host']
    user = args.user if args.user else file_config['user']
    password = args.password if args.password else file_config['password']
    port = args.port if args.port != 22 else file_config.get('port', 22)

    # 3. 校验必要参数
    if not host:
        logger.error('缺少服务器地址，请通过 --host 或 --config-file 指定')
        return 1
    if not user:
        logger.error('缺少 SSH 用户，请通过 --user 或 --config-file 指定')
        return 1
    if not password:
        logger.error('缺少 SSH 密码，请通过 --password 或 --config-file 指定')
        return 1

    # 4. 获取命令
    if args.command:
        command = args.command
    else:
        if not args.args:
            logger.error('必须通过 --command 或命令参数指定要执行的远程命令。')
            return 1
        # 支持 -- 作为命令分隔符（argparse REMAINDER 会把 -- 当作第一个元素）
        arg_list = list(args.args)
        if arg_list and arg_list[0] == '--':
            arg_list = arg_list[1:]
        if not arg_list:
            logger.error('必须通过 --command 或命令参数指定要执行的远程命令。')
            return 1
        command = ' '.join(arg_list).strip()

    return ssh_exec(
        host=host,
        port=port,
        user=user,
        password=password,
        command=command,
        timeout=args.timeout,
    )


if __name__ == '__main__':
    sys.exit(main())
