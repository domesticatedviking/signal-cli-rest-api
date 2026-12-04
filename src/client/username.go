package client

import (
	"encoding/base64"
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"strings"

	"github.com/gofrs/uuid"
	qrcode "github.com/skip2/go-qrcode"
)

// UsernameInfo is the account's own Signal username and its share link, as
// signal-cli last stored them. Both are empty when no username is known.
type UsernameInfo struct {
	Username     string `json:"username"`
	UsernameLink string `json:"username_link"`
}

// usernameLinkBaseUrl is the prefix signal-cli and the Signal apps use for username links.
const usernameLinkBaseUrl = "https://signal.me/#eu/"

// ErrAccountNotFound is returned when signal-cli has no local data for the account.
var ErrAccountNotFound = errors.New("account not found on this server")

// GetUsername reads the account's username and username link from signal-cli's
// local account file. It doesn't contact the Signal servers, so it works in every
// mode and while signal-cli is busy.
func (s *SignalClient) GetUsername(account string) (UsernameInfo, error) {
	return readUsernameInfo(s.signalCliConfig, account)
}

func readUsernameInfo(configDir string, account string) (UsernameInfo, error) {
	info := UsernameInfo{}
	dataDir := filepath.Join(configDir, "data")

	raw, err := os.ReadFile(filepath.Join(dataDir, "accounts.json"))
	if err != nil {
		if os.IsNotExist(err) {
			return info, ErrAccountNotFound
		}
		return info, err
	}
	var accounts struct {
		Accounts []struct {
			Path   string  `json:"path"`
			Number *string `json:"number"`
			Uuid   *string `json:"uuid"`
		} `json:"accounts"`
	}
	if err := json.Unmarshal(raw, &accounts); err != nil {
		return info, err
	}

	path := ""
	for _, a := range accounts.Accounts {
		if (a.Number != nil && *a.Number == account) || (a.Uuid != nil && strings.EqualFold(*a.Uuid, account)) {
			path = a.Path
			break
		}
	}
	// The path is a file name inside the data folder; refuse anything else.
	if path == "" || path != filepath.Base(path) {
		return info, ErrAccountNotFound
	}

	raw, err = os.ReadFile(filepath.Join(dataDir, path))
	if err != nil {
		return info, err
	}
	var stored struct {
		Username             *string `json:"username"`
		UsernameLinkEntropy  *string `json:"usernameLinkEntropy"`
		UsernameLinkServerId *string `json:"usernameLinkServerId"`
	}
	if err := json.Unmarshal(raw, &stored); err != nil {
		return info, err
	}
	if stored.Username != nil {
		info.Username = *stored.Username
	}
	if stored.UsernameLinkEntropy != nil && stored.UsernameLinkServerId != nil {
		if link, err := buildUsernameLink(*stored.UsernameLinkEntropy, *stored.UsernameLinkServerId); err == nil {
			info.UsernameLink = link
		}
	}
	return info, nil
}

// buildUsernameLink rebuilds https://signal.me/#eu/<entropy||serverId> the way
// signal-cli's UsernameLinkUrl does: the 32-byte entropy followed by the 16 bytes
// of the server ID, base64url-encoded without padding.
func buildUsernameLink(entropyB64 string, serverId string) (string, error) {
	entropy, err := base64.StdEncoding.DecodeString(entropyB64)
	if err != nil {
		return "", err
	}
	if len(entropy) != 32 {
		return "", errors.New("unexpected username link entropy length")
	}
	id, err := uuid.FromString(serverId)
	if err != nil {
		return "", err
	}
	payload := append(entropy, id.Bytes()...)
	return usernameLinkBaseUrl + base64.RawURLEncoding.EncodeToString(payload), nil
}

// UsernameLinkQrCode renders a username link as a PNG QR code.
func UsernameLinkQrCode(link string, size int) ([]byte, error) {
	if !strings.HasPrefix(link, usernameLinkBaseUrl) {
		return nil, errors.New("not a username link")
	}
	return qrcode.Encode(link, qrcode.Medium, size)
}
