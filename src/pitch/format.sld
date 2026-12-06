;; -*- mode: scheme; coding: utf-8 -*-
;; Copyright © 2026 Brent Benson
;; SPDX-License-Identifier: MIT

;; The pipeline: source text in, formatted text out, or a reason why not.
;;
;;   tokenize -> parse -> cst->document -> layout -> align -> check
;;
;; This is the first thing that runs the safety checks against real output, and
;; the shape of the interface is what keeps that honest. check-output takes two
;; source *texts*, and the text it is given here is the string alignment
;; returned. There is no in-memory tree on that path, and no way to put one
;; there: check-output does not accept a tree. docs/DESIGN.md §1 calls comparing
;; a tree against itself the vacuousness trap, and the reason it is avoidable
;; here is structural rather than a matter of remembering.
;;
;; ALIGNMENT RUNS BEFORE THE CHECKS, AND NOTHING RUNS AFTER THEM. The text
;; handed to check-output is character for character the text returned on
;; success. A pass placed after verification would return text nothing had
;; checked while still reporting success -- the exact failure the check
;; apparatus exists to prevent, and invisible, because the status would look the
;; same. The cost of this ordering is that alignment can turn a passing format
;; into a check failure, which is the correct failure mode: the pass only widens
;; a run of spaces between two tokens, so layer 1 sees the same token sequence
;; and layer 2 the same data, and if either ever disagrees something is
;; genuinely wrong.
;;
;; REFUSAL IS THE COMMON CASE FOR ANYTHING DOUBTFUL. An unclean parse is not
;; formatted, a source whose multi-line tokens carry a line ending the engine
;; cannot reproduce is not formatted, and output that fails a check is not
;; returned at all. Tolerant parsing is required of a formatter run from an
;; editor on a half-typed buffer; tolerant *output* is not, and returning text
;; pitch could not verify -- under any status -- invites a caller to write it to
;; a file, which is the one failure the whole check apparatus exists to prevent.
;;
;; Taint is not a failure. A document whose layouts all pass the computation
;; width renders normally and reports that the search stopped proving
;; minimality. The text is complete, valid, and checked like any other; what was
;; withdrawn is the claim that nothing cheaper exists.

(define-library (pitch format)
(export
  format-source format-result? format-result-status format-result-detail
  format-result-tainted?)
(import
  (scheme base)
  (pitch align)
  (pitch parse)
  (pitch print)
  (pitch check)
  (pitch config)
  (pitch cost)
  (pitch cst)
  (pitch layout)
  (pitch lines)
  (pitch reader))
(begin

  (define-syntax let-values
    (syntax-rules ()
      ((_ (((name ...) producer)) body ...)
        (call-with-values (lambda () producer) (lambda (name ...) body ...)))))

  ;; status   one of ok, unclean-parse, unsupported-line-ending, check-failed
  ;; detail   what belongs to that status: a diagnostics list, the offending
  ;;          token, the failing layer, or #f
  ;; tainted? whether the layout engine proved its result minimal
  (define-record-type <format-result> (make-format-result status detail
                                       tainted?) format-result?
    (status format-result-status)
    (detail format-result-detail)
    (tainted? format-result-tainted?))

  ;;; Stage 2: line endings the engine cannot reproduce
  ;;
  ;; The resolver renders every break as a linefeed. Between tokens that is
  ;; harmless -- those endings live in whitespace, which the formatter re-derives,
  ;; and re-deriving whitespace is the one change pitch is allowed to make. Inside
  ;; a token it is not: a CRLF within a multi-line string or a #| |# block is part
  ;; of a text that token equivalence compares, and emitting it as a linefeed
  ;; would change that text.
  ;;
  ;; So such a source is refused up front. Normalizing it is prohibited -- the
  ;; declared-normalizations list is empty and every entry needs a proposal
  ;; arguing for it -- and letting layer 1 catch it after the fact would report a
  ;; printer bug for what is really a known unsupported input. This can be lifted
  ;; by teaching (pitch doc) which ending to render, which is a change to the
  ;; algebra and wants its own proposal.
  ;;
  ;; The trailing ending of a line comment is not interior and is not screened:
  ;; the printer splits it off and emits an explicit break in its place.
  (define (foreign-interior-ending? text)
    (let* ((body (strip-final-line-ending text)) (n (string-length body)))
      (let loop ((i 0))
        (cond
          ((= i n) #f)
          ((char=? (string-ref body i) #\x0a) (loop (+ i 1)))
          ((line-ending-char? (string-ref body i)) #t)
          (else (loop (+ i 1)))))))

  (define (find-foreign-token tokens)
    (cond
      ((null? tokens) #f)
      ((foreign-interior-ending? (token-text (car tokens))) (car tokens))
      (else (find-foreign-token (cdr tokens)))))

  ;;; The pipeline

  ;; Stages 1 to 3.5: everything that needs the tree, the document or the
  ;; resolver's memo tables. It returns either a refusal, or only the aligned
  ;; text and the taint flag -- a string and a boolean -- so that when it
  ;; returns, nothing built from the source is still referenced.
  ;;
  ;; That is a cost decision, not a correctness one. The checks re-tokenize and
  ;; re-parse both texts and allocate accordingly, and the collector marks the
  ;; live heap on every cycle. Run while the document and memo tables were still
  ;; in scope, verification paid to mark them over and over: issue #15's
  ;; residual, measured in the reduce-formatting-cost change as collector time
  ;; scaling with the live heap. The texts check-output receives are exactly
  ;; the ones it received before, so verification is unchanged in kind and in
  ;; strength; only what it has to step over is smaller.
  ;;
  ;;   (values 'refused format-result)
  ;;   (values 'rendered (cons aligned-text tainted?))
  (define (render source filename table width)
    (let-values (((tree diagnostics) (parse-source source filename)))
      (cond
        ;; Stage 1. A tree is clean exactly when its diagnostics list is empty,
        ;; and an unclean one is refused rather than repaired.
        ((not (null? diagnostics))
          (values 'refused (make-format-result 'unclean-parse diagnostics #f)))
        (else
          (let ((foreign (find-foreign-token (cst-tokens tree))))
            (cond
              ;; Stage 2.
              (foreign
                (values 'refused
                        (make-format-result 'unsupported-line-ending foreign #f)))
              (else
                ;; Stage 3. A document with no layout at all raises out of
                ;; (pitch layout), and is deliberately not caught: that is a bug
                ;; in the translation, not a property of the input, and turning
                ;; it into a status would hide it.
                (let-values (((output result) (layout (cst->document tree table)
                                                      (default-cost-factory width))))
                  ;; Stage 3.5. Trailing comments the source aligned are put
                  ;; back at a column derived from the code as reflowed. The
                  ;; source text is an input because the alignment is only
                  ;; visible there; the width is the same one layout used, so a
                  ;; run is never aligned into an overflow the cost model did
                  ;; not price.
                  (values 'rendered
                          (cons (align-trailing-comments source output width)
                                (layout-result-tainted? result)))))))))))

  (define (format-source source filename config)
    (unless (resolved-config? config)
      (error 'format-source "Expected a resolved configuration" config))
    (let-values (((kind payload)
                   (render source
                           filename
                           (config-style-table config (config-dialect config))
                           (config-width config))))
      (if (eq? kind 'refused)
          (values #f payload)
          (let ((aligned (car payload)) (tainted? (cdr payload)))
            ;; Stage 4. Two texts: the one that came in, and the one about to be
            ;; returned. Never the tree either was built from, and never a text
            ;; some later stage will still touch.
            (let-values (((ok? layer detail) (check-output source aligned)))
              (if ok?
                  (values aligned (make-format-result 'ok #f tainted?))
                  (values #f
                          (make-format-result 'check-failed
                                              (if layer (cons layer detail) detail)
                                              tainted?))))))))))
