package api

import (
	_ "embed"
	"net/http"

	"github.com/gin-gonic/gin"
)

//go:embed setup_ui/index.html
var setupPage []byte

// SetupPage serves a small web page for recovering an account with its
// Recovery Key, editing the profile and sending a test message.
// It only calls the public REST endpoints, using relative URLs so it also
// works behind a reverse proxy such as Home Assistant ingress.
func (a *Api) SetupPage(c *gin.Context) {
	c.Header("Cache-Control", "no-store")
	c.Data(http.StatusOK, "text/html; charset=utf-8", setupPage)
}
