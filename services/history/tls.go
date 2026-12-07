package main

import (
	"crypto/tls"
	"log/slog"
	"net"
	"net/http"
	"os"
	"sync"
	"time"
)

type certReloader struct {
	certFile, keyFile string
	mu                sync.Mutex
	cert              *tls.Certificate
	certStat, keyStat fileStamp
	checked           time.Time
}

type fileStamp struct {
	mod  time.Time
	size int64
}

func stamp(path string) (fileStamp, error) {
	fi, err := os.Stat(path)
	if err != nil {
		return fileStamp{}, err
	}
	return fileStamp{fi.ModTime(), fi.Size()}, nil
}

func newCertReloader(certFile, keyFile string) (*certReloader, error) {
	r := &certReloader{certFile: certFile, keyFile: keyFile}
	if err := r.load(); err != nil {
		return nil, err
	}
	return r, nil
}

func (r *certReloader) load() error {
	cs, err := stamp(r.certFile)
	if err != nil {
		return err
	}
	ks, err := stamp(r.keyFile)
	if err != nil {
		return err
	}
	cert, err := tls.LoadX509KeyPair(r.certFile, r.keyFile)
	if err != nil {
		return err
	}
	r.cert, r.certStat, r.keyStat = &cert, cs, ks
	return nil
}

func (r *certReloader) GetCertificate(*tls.ClientHelloInfo) (*tls.Certificate, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	if time.Since(r.checked) >= time.Second {
		r.checked = time.Now()
		cs, cerr := stamp(r.certFile)
		ks, kerr := stamp(r.keyFile)
		if cerr == nil && kerr == nil && (cs != r.certStat || ks != r.keyStat) {
			if err := r.load(); err != nil {
				slog.Warn("tls pair not reloaded, keeping the previous one", "err", err)
			} else {
				slog.Info("tls pair reloaded")
			}
		}
	}
	return r.cert, nil
}

func serve(ln net.Listener, h http.Handler, r *certReloader) error {
	srv := &http.Server{Handler: h, ReadHeaderTimeout: 10 * time.Second}
	if r == nil {
		return srv.Serve(ln)
	}
	srv.TLSConfig = &tls.Config{MinVersion: tls.VersionTLS12, GetCertificate: r.GetCertificate}
	return srv.ServeTLS(ln, "", "")
}
