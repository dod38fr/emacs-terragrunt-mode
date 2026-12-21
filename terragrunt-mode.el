;;; terragrunt-mode.el --- Major mode for terragrunt configuration file -*- lexical-binding: t -*-

;; Copyright (C) 2017 by Syohei YOSHIDA
;; 2025, Dominique Dumont

;; original version copied from terraform-mode, then adapted to terragrunt

;; Author: Dominique Dumont <domi.dumont@free.fr>
;; URL: https://github.com/dod38fr/emacs-terragrunt-mode
;; Version: 0.01
;; Package-Requires: ((emacs "24.3") (hcl-mode "0.03") (dash "2.17.0"))

;; This program is free software; you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation, either version 3 of the License, or
;; (at your option) any later version.

;; This program is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;; GNU General Public License for more details.

;; You should have received a copy of the GNU General Public License
;; along with this program.  If not, see <http://www.gnu.org/licenses/>.

;;; Commentary:

;; Major mode of terragrunt configuration file.  terragrunt-mode provides
;; syntax highlighting, indentation function and formatting.

;; Format the current buffer with terragrunt-format-buffer.  To always
;; format terragrunt buffers when saving, use:
;;   (setq terragrunt-format-on-save t)

;;; Code:

(require 'cl-lib)
(require 'rx)
(require 'hcl-mode)
(require 'dash)
(require 'thingatpt)
(require 'outline)

(defgroup terragrunt nil
  "Major mode of Terragrunt configuration file."
  :group 'languages)

(defcustom terragrunt-indent-level 2
  "The tab width to use when indenting."
  :type 'integer
  :group 'terragrunt-mode)

(defcustom terragrunt-format-on-save nil
  "Format buffer on save."
  :type 'boolean
  :group 'terragrunt-mode)

(defcustom terragrunt-command "terragrunt"
  "Command used to invoke terragrunt."
  :type 'string
  :group 'terragrunt-mode)

;; (defface terragrunt-resource-type-face
;;   '((t :inherit font-lock-type-face))
;;   "Face for resource names."
;;   :group 'terragrunt-mode)

;; (defface terragrunt-resource-name-face
;;   '((t :inherit font-lock-function-name-face))
;;   "Face for resource names."
;;   :group 'terragrunt-mode)

(defface terragrunt-builtin-face
  '((t :inherit font-lock-builtin-face))
  "Face for builtins."
  :group 'terragrunt-mode)

(defface terragrunt-variable-name-face
  '((t :inherit font-lock-variable-name-face))
  "Face for variables."
  :group 'terragrunt-mode)

(defconst terragrunt--constants-regexp
  (concat "\\(?:^\\|[^.]\\)" (regexp-opt '("null") 'words)))

(defconst terragrunt--block-builtins-without-name-or-type-regexp
  (rx line-start
      (zero-or-more space)
      (group-n 1 (or "terraform" "locals" "remote_state" "dependencies" "exclude" "errors"))
      (or (one-or-more space) "{")))

(defconst terragrunt--block-builtins-with-name-only
  (rx (or "include" "dependency" "generate" "feature")))

(defconst terragrunt--block-builtins-with-name-only--builtin-highlight-regexp
  (eval `(rx line-start
         (zero-or-more space)
         (group-n 1 (regexp ,(eval terragrunt--block-builtins-with-name-only)))
         (one-or-more space))))

(defconst terragrunt--block-builtins-with-name-only--name-highlight-regexp
  (eval `(rx (regexp ,(eval terragrunt--block-builtins-with-name-only--builtin-highlight-regexp))
         (group-n 2 (+? (not space)))
         (one-or-more space) "{")))

(defconst terragrunt--attribute-name-rx
  (rx (or "inputs" "download_dir" "prevent_destroy" "iam_role" "iam_assume_role_duration"
          "iam_assume_role_session_name" "iam_web_identity_token"
          "terraform_binary" "terraform_version_constraint")))

(defconst terragrunt--attribute-assignment-statement
  (eval `(rx line-start
      (zero-or-more space)
      (group-n 1 (regexp, (eval terragrunt--attribute-name-rx)))
      (zero-or-more space)
      "=")))

(defconst terragrunt--assignment-statement
  (rx line-start
      (zero-or-more space)
      (group-n 1 (minimal-match (one-or-more any)))
      (zero-or-more space)
      "="))

(defvar terragrunt-font-lock-keywords
  `((,terragrunt--assignment-statement 1 'terragrunt-variable-name-face)
    (,terragrunt--block-builtins-without-name-or-type-regexp 1 'terragrunt-builtin-face)
    (,terragrunt--attribute-assignment-statement 1 'terragrunt-builtin-face)
    (,terragrunt--block-builtins-with-name-only--builtin-highlight-regexp 1 'terragrunt-builtin-face)
    (,terragrunt--block-builtins-with-name-only--name-highlight-regexp
      (1 'terragrunt-builtin-face)
      (2 'terragrunt-resource-name-face t))
   (,terragrunt--constants-regexp 1 'font-lock-constant-face)
    ,@hcl-font-lock-keywords))

(defun terragrunt-format-buffer ()
  "Rewrite current buffer in a canonical format using terragrunt fmt."
  (interactive)
  (let ((buf (get-buffer-create "*terragrunt-fmt*")))
    (if (zerop (call-process-region (point-min) (point-max)
                                    terragrunt-command nil buf nil "hcl" "format" "--no-color" "-"))
        (let ((point (point))
              (window-start (window-start)))
          (erase-buffer)
          (insert-buffer-substring buf)
          (when (/= terragrunt-indent-level 2)
            (indent-region (point-min) (point-max)))
          (goto-char point)
          (set-window-start nil window-start))
      (message "terragrunt hcl fmt: %s" (with-current-buffer buf (buffer-string))))
    (kill-buffer buf)))

(defun terragrunt-format-region ()
  "Rewrite current region in a canonical format using terragrunt fmt."
  (interactive)
  (let ((buf (get-buffer-create "*terragrunt-fmt*")))
    (when (use-region-p)
    (if (zerop (call-process-region (region-beginning) (region-end)
                                    terragrunt-command nil buf nil "hcl" "fmt" "-"))
        (let ((point (region-end))
              (window-start (region-beginning)))
          (delete-region window-start point)
          (insert-buffer-substring buf)
          (goto-char point)
          (set-window-start nil window-start))
      (message "terragrunt hcl fmt: %s" (with-current-buffer buf (buffer-string))))
    (kill-buffer buf))))

(define-minor-mode terragrunt-format-on-save-mode
  "Run terragrunt-format-buffer before saving current buffer."
  :lighter ""
  (if terragrunt-format-on-save-mode
      (add-hook 'before-save-hook #'terragrunt-format-buffer nil t)
    (remove-hook 'before-save-hook #'terragrunt-format-buffer t)))

(defun terragrunt--generate-imenu ()
  (let ((search-results (make-hash-table :test #'equal))
        (menu-list '()))
    (save-match-data

      (goto-char (point-min))
      (while (re-search-forward terragrunt--block-builtins-with-name-only--name-highlight-regexp nil t)
        (let* ((key (match-string 1))
               (name (match-string 2))
               (location (match-beginning 2))
               (resource-name (replace-regexp-in-string "\"" "" (concat key " " name))))
          (-if-let (matches (gethash key search-results))
              (puthash key (push (cons resource-name location) matches) search-results)
            (puthash key (list (cons resource-name location)) search-results))))

      (maphash (lambda (k v) (push `(,k ,@v) menu-list)) search-results)
      menu-list)))

(defun terragrunt--outline-level ()
  "Return the depth to which a statement is nested in the outline.

See also `outline-level'."
  (or (cdr (assoc (match-string 1) outline-heading-alist))
      (- (match-end 1) (match-beginning 1))))

(defun terragrunt--setup-outline-mode ()
  (set (make-local-variable 'outline-level) #'terragrunt--outline-level)

  (let ((terragrunt-keywords
         (list "terraform" "locals" "input" "dependencies" "dependency"
               )))
    (set (make-local-variable 'outline-regexp)
         (concat
          "^"
          (regexp-opt terragrunt-keywords 'symbols)
          "[[:blank:]].*{[[:blank:]]*$"))
    (set (make-local-variable 'outline-heading-alist)
         (mapcar
          (lambda (item) (cons item 2))
          terragrunt-keywords))))

(defun terragrunt-toggle-or-indent (&optional arg)
  "Toggle visibility of block under point or indent.

If the point is not at the heading, call
`indent-for-tab-command'."
  (interactive)
  (if (and outline-minor-mode (outline-on-heading-p))
      (outline-toggle-children)
    (indent-for-tab-command arg)))

(defvar terragrunt-mode-map
  (let ((map (make-sparse-keymap)))
    (define-key map (kbd "C-c C-f") #'outline-toggle-children)
    map))

;;;###autoload
(define-derived-mode terragrunt-mode hcl-mode "Terragrunt"
  "Major mode for editing terragrunt configuration file"

  (setq font-lock-defaults '((terragrunt-font-lock-keywords)))
  (when terragrunt-format-on-save
    (terragrunt-format-on-save-mode 1))

  ;; indentation
  (make-local-variable 'terragrunt-indent-level)
  (setq hcl-indent-level terragrunt-indent-level)

  ;; outline
  (terragrunt--setup-outline-mode)

  ;; imenu
  (set (make-local-variable 'imenu-sort-function) 'imenu--sort-by-name)
  (setq imenu-create-index-function 'terragrunt--generate-imenu)
  (imenu-add-to-menubar "Terragrunt")
  )

;;;###autoload
(add-to-list 'auto-mode-alist '("\\.hcl\\'" . terragrunt-mode))

(provide 'terragrunt-mode)

;;; terragrunt-mode.el ends here
