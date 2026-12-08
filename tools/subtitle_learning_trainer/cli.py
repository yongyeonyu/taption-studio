"""Command-line entry point for the network-free Mac trainer."""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

from .catalog import DEFAULT_MODEL_ID, MODEL_CATALOG
from .jobs import (
    DEFAULT_JOB_WORKER,
    JOB_WORKERS,
    cancel_job,
    create_job_request,
    resume_job,
    run_job,
    status_job,
)
from .pipeline import (
    TrainerError,
    package_artifact,
    prepare_dataset,
    train_pipeline,
    verify_manifest,
)


def _path(value: str) -> Path:
    return Path(value).expanduser().resolve()


def _parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(prog="subtitle-learning-trainer")
    subparsers = parser.add_subparsers(dest="command", required=True)

    prepare = subparsers.add_parser(
        "prepare", help="validate and source-split a JSONL or iPad manifest dataset"
    )
    prepare.add_argument("--input", required=True, type=_path)
    prepare.add_argument("--output", required=True, type=_path)
    prepare.add_argument("--language", required=True)
    prepare.add_argument("--model", choices=sorted(MODEL_CATALOG), default=DEFAULT_MODEL_ID)

    train = subparsers.add_parser("train", help="fit style/boundary artifacts and a real MLX adapter")
    train.add_argument("--prepared", required=True, type=_path)
    train.add_argument("--output", required=True, type=_path)
    train.add_argument("--model", choices=sorted(MODEL_CATALOG), default=DEFAULT_MODEL_ID)
    train.add_argument("--model-dir", required=True, type=_path)
    adapter_group = train.add_mutually_exclusive_group(required=True)
    adapter_group.add_argument("--adapter-dir", type=_path)
    adapter_group.add_argument("--run-mlx", action="store_true")
    train.add_argument("--iterations", type=int, default=100)
    train.add_argument("--batch-size", type=int, default=1)
    train.add_argument("--minimum-style-samples", type=int, default=20)
    train.add_argument("--minimum-boundary-samples", type=int, default=3)
    train.add_argument("--signing-key", type=_path)
    train.add_argument("--allow-unsigned", action="store_true", help="development/tests only")

    verify = subparsers.add_parser("verify", help="verify manifest signature and all covered file hashes")
    verify.add_argument("--manifest", required=True, type=_path)
    verify.add_argument("--public-key", type=_path)
    verify.add_argument("--allow-unsigned", action="store_true")

    package = subparsers.add_parser(
        "package", help="package one verified trainer artifact for iPad import"
    )
    package.add_argument("--manifest", required=True, type=_path)
    package.add_argument("--output", required=True, type=_path)
    package.add_argument(
        "--role",
        choices=("style_policy", "boundary_timing", "llm_adapter"),
        default="llm_adapter",
    )
    package.add_argument("--public-key", type=_path)
    package.add_argument("--allow-unsigned", action="store_true")

    job = subparsers.add_parser("job", help="create or operate a local resumable training job")
    job_commands = job.add_subparsers(dest="job_command", required=True)

    create = job_commands.add_parser(
        "create", aliases=("request",), help="write a versioned local job request"
    )
    create.add_argument("--input", required=True, type=_path)
    create.add_argument("--job-dir", "--workspace", required=True, dest="job_dir", type=_path)
    create.add_argument("--language", required=True)
    create.add_argument("--model", choices=sorted(MODEL_CATALOG), default=DEFAULT_MODEL_ID)
    create.add_argument("--model-dir", required=True, type=_path)
    create_adapter_group = create.add_mutually_exclusive_group(required=True)
    create_adapter_group.add_argument("--adapter-dir", type=_path)
    create_adapter_group.add_argument("--run-mlx", action="store_true")
    create.add_argument("--iterations", type=int, default=100)
    create.add_argument("--batch-size", type=int, default=1)
    create.add_argument("--minimum-style-samples", type=int, default=20)
    create.add_argument("--minimum-boundary-samples", type=int, default=3)
    create.add_argument("--signing-key", type=_path, help="used when the job is run; never stored")
    create.add_argument("--allow-unsigned", action="store_true")
    create.add_argument(
        "--worker", choices=JOB_WORKERS, default=DEFAULT_JOB_WORKER,
        help="which worker the job is meant for; the contract is otherwise identical",
    )

    run = job_commands.add_parser("run", aliases=("start",), help="run safe incomplete job stages")
    run.add_argument("--request", required=True, type=_path)
    run.add_argument("--signing-key", type=_path, help="used only for this run; never stored")
    run.add_argument("--public-key", type=_path)
    run.add_argument(
        "--worker", choices=JOB_WORKERS, default=DEFAULT_JOB_WORKER,
        help="the worker this process is; a job assigned to another worker is refused",
    )

    resume = job_commands.add_parser("resume", help="clear cancellation and resume safe incomplete stages")
    resume.add_argument("--request", required=True, type=_path)
    resume.add_argument("--signing-key", type=_path, help="used only for this run; never stored")
    resume.add_argument("--public-key", type=_path)
    resume.add_argument("--worker", choices=JOB_WORKERS, default=DEFAULT_JOB_WORKER)

    cancel = job_commands.add_parser("cancel", help="publish a cancellation marker")
    cancel.add_argument("--request", required=True, type=_path)

    status = job_commands.add_parser("status", aliases=("inspect",), help="read the published job state")
    status.add_argument("--request", required=True, type=_path)
    return parser


def main(argv: list[str] | None = None) -> int:
    args = _parser().parse_args(argv)
    try:
        if args.command == "prepare":
            result = prepare_dataset(args.input, args.output, args.language, args.model)
        elif args.command == "train":
            result = train_pipeline(
                prepared_dir=args.prepared,
                output_dir=args.output,
                model_id=args.model,
                model_dir=args.model_dir,
                adapter_dir=args.adapter_dir,
                run_mlx=args.run_mlx,
                iterations=args.iterations,
                batch_size=args.batch_size,
                minimum_style_samples=args.minimum_style_samples,
                minimum_boundary_samples=args.minimum_boundary_samples,
                signing_key=args.signing_key,
                allow_unsigned=args.allow_unsigned,
            )
        elif args.command == "verify":
            result = verify_manifest(
                manifest_path=args.manifest,
                public_key=args.public_key,
                allow_unsigned=args.allow_unsigned,
            )
        elif args.command == "package":
            result = package_artifact(
                manifest_path=args.manifest,
                output_path=args.output,
                role=args.role,
                public_key=args.public_key,
                allow_unsigned=args.allow_unsigned,
            )
        else:
            if args.job_command in {"create", "request"}:
                result = create_job_request(
                    input_path=args.input,
                    job_dir=args.job_dir,
                    language=args.language,
                    model_id=args.model,
                    model_dir=args.model_dir,
                    adapter_dir=args.adapter_dir,
                    run_mlx=args.run_mlx,
                    iterations=args.iterations,
                    batch_size=args.batch_size,
                    minimum_style_samples=args.minimum_style_samples,
                    minimum_boundary_samples=args.minimum_boundary_samples,
                    signing_key=args.signing_key,
                    allow_unsigned=args.allow_unsigned,
                    worker=args.worker,
                )
            elif args.job_command in {"run", "start"}:
                result = run_job(
                    args.request,
                    signing_key=args.signing_key,
                    public_key=args.public_key,
                    worker=args.worker,
                )
            elif args.job_command == "resume":
                result = resume_job(
                    args.request,
                    signing_key=args.signing_key,
                    public_key=args.public_key,
                    worker=args.worker,
                )
            elif args.job_command == "cancel":
                result = cancel_job(args.request)
            else:
                result = status_job(args.request)
    except TrainerError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 2
    print(json.dumps(result, ensure_ascii=False, sort_keys=True))
    return 2 if result.get("status") == "failed" else 0


if __name__ == "__main__":
    raise SystemExit(main())
