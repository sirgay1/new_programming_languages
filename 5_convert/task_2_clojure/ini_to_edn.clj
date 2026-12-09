(require '[clojure.java.io :as io]
         '[clojure.string :as string])

(defn invalid [number message]
  (throw (ex-info (str "Line " number ": " message) {})))

(defn read-ini [lines]
  (loop [remaining (seq lines), number 1, section nil, sections {}]
    (if (nil? remaining)
      sections
      (let [line (string/trim (first remaining))
            following (next remaining)
            next-number (inc number)]
        (cond
          (or (empty? line) (string/starts-with? line ";") (string/starts-with? line "#"))
          (recur following next-number section sections)

          (string/starts-with? line "[")
          (let [[_ raw-name] (re-matches #"\[([^\[\]]+)\]" line)
                name (some-> raw-name string/trim)]
            (when (string/blank? name) (invalid number "invalid section header"))
            (when (contains? sections name) (invalid number "duplicate section"))
            (recur following next-number name (assoc sections name {})))

          :else
          (let [[raw-key value] (string/split line #"=" 2)
                key (string/trim raw-key)]
            (when (or (nil? value) (empty? key)) (invalid number "expected key=value"))
            (when (nil? section) (invalid number "parameter outside a section"))
            (when (contains? (get sections section) key) (invalid number "duplicate key"))
            (recur following next-number section
                   (assoc-in sections [section key] (string/trim value)))))))))

(try
  (when (not= 2 (count *command-line-args*))
    (throw (ex-info "Usage: clojure ini_to_edn.clj INPUT.ini OUTPUT.edn" {})))
  (let [[input output] *command-line-args*
        data (with-open [reader (io/reader input :encoding "UTF-8")]
               (read-ini (line-seq reader)))]
    (spit output (str (pr-str data) "\n") :encoding "UTF-8"))
  (catch Exception error
    (binding [*out* *err*] (println (.getMessage error)))
    (System/exit 1)))
