package utils

import (
	"errors"
	"regexp"
	"strings"
)

var (
	recoveryKeyPattern = regexp.MustCompile(`^[\x21-\x7E]{64}$`)
	totpPattern        = regexp.MustCompile(`^[0-9]{6}$`)
	recoveryKeyStrip   = strings.NewReplacer(" ", "", "\t", "", "\n", "", "\r", "")
)

// NormalizeRecoveryKey removes the whitespace Signal uses to group the
// 64-character Recovery Key for display, and checks that 64 printable characters
// are left. Everything else (case, alphabet) is left to signal-cli to judge.
func NormalizeRecoveryKey(s string) (string, error) {
	key := recoveryKeyStrip.Replace(strings.TrimSpace(s))
	if !recoveryKeyPattern.MatchString(key) {
		return "", errors.New("Couldn't process request - the recovery key must be 64 characters (spaces and line breaks are ignored)")
	}
	return key, nil
}

// IsTotp reports whether s is a six-digit TOTP code.
func IsTotp(s string) bool {
	return totpPattern.MatchString(s)
}

// sensitiveCliFlags are signal-cli options whose value must never be logged.
var sensitiveCliFlags = map[string]bool{
	"--recovery-key": true,
	"--totp":         true,
	"--pin":          true,
	"-p":             true,
}

// RedactCliArgs returns a copy of args with the values of secret options replaced by "***".
func RedactCliArgs(args []string) []string {
	out := make([]string, len(args))
	copy(out, args)
	for i := 0; i < len(out)-1; i++ {
		if sensitiveCliFlags[out[i]] {
			out[i+1] = "***"
		}
	}
	return out
}

var sensitiveJsonRpcFields = regexp.MustCompile(`("(?:recovery-key|recoveryKey|totp|pin)"\s*:\s*)"[^"]*"`)

// RedactJsonRpc masks secret fields in a JSON-RPC request before it is logged.
func RedactJsonRpc(s string) string {
	return sensitiveJsonRpcFields.ReplaceAllString(s, `$1"***"`)
}
