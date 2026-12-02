# Migration from 0.2 to 0.3

Version 0.3 exits nonzero when `roxctl image scan` fails or returns empty output. This lets a PipelineTask's configured `retries` retry the whole task, including exchanging a fresh service-account token. If all retries fail, the TaskRun fails instead of completing with only `TEST_OUTPUT: ERROR`; downstream task steps do not run on that failed attempt.

There are no parameter or result changes. Update the task bundle reference to version 0.3 to use this behavior. Existing pipelines that rely on continuing after a scan error should remain on 0.2 or account for the TaskRun failure.
