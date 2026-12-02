#!/usr/bin/env bash

set -o errexit
set -o pipefail
set -o nounset

# Runs the rox-image-scan step of task/roxctl-scan/0.3 against a stubbed roxctl,
# so its failure paths are covered without a cluster, ACS or registry access.
#
# TASK_FILE can point at a modified copy of the task, e.g. to confirm the test
# catches an exit 0 regression.

ROOT="$(git rev-parse --show-toplevel)"
TASK_FILE="${TASK_FILE:-${ROOT}/task/roxctl-scan/0.3/roxctl-scan.yaml}"

workdir="$(mktemp -d)"
trap 'rm -rf "${workdir}"' EXIT
mkdir -p "${workdir}/bin" "${workdir}/tekton-home"

test_output="${workdir}/test-output"
step_script="${workdir}/rox-image-scan.sh"

# Tekton substitutes these before bash runs the step script
yq -r '.spec.steps[] | select(.name == "rox-image-scan").script' "${TASK_FILE}" |
    sed -e "s|\$(results.TEST_OUTPUT.path)|${test_output}|g" \
        -e "s|\$(context.task.name)|roxctl-scan|g" \
        -e "s|/tekton/home|${workdir}/tekton-home|g" > "${step_script}"

stub_roxctl() {
    cat > "${workdir}/bin/roxctl" <<EOF
#!/usr/bin/env bash
${1}
EOF
    chmod +x "${workdir}/bin/roxctl"
}

# Runs the step script and keeps its exit status in ${status}
run_step_script() {
    rm -f "${test_output}" "${workdir}/tekton-home/rox-output-"*.json
    status=0
    PATH="${workdir}/bin:${PATH}" \
        IMAGE=quay.io/konflux-ci/konflux-test:v1.5.4 \
        INSECURE=false \
        CLIENT_TIMEOUT=10m \
        bash "${step_script}" || status=$?
    echo
}

check() {
    if [[ "${2}" != "${3}" ]]; then
        echo "FAIL: ${1}: expected '${3}', got '${2}'" >&2
        exit 1
    fi
    echo "PASS: ${1}"
}

stub_roxctl 'echo "{\"vulnerabilities\": []}"'
run_step_script
check "successful scan exits 0" "${status}" 0
check "successful scan writes no TEST_OUTPUT" \
    "$([[ -e "${test_output}" ]] && echo written || echo absent)" absent

stub_roxctl 'echo "stub roxctl: scan failed" >&2; exit 1'
run_step_script
check "failed roxctl exits 1" "${status}" 1
check "failed roxctl writes TEST_OUTPUT ERROR" "$(jq -r '.result' "${test_output}")" ERROR

stub_roxctl 'exit 0'
run_step_script
check "empty scan output exits 1" "${status}" 1
check "empty scan output writes TEST_OUTPUT ERROR" "$(jq -r '.result' "${test_output}")" ERROR

echo "All rox-image-scan checks passed"
