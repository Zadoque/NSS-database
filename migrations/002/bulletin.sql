ALTER TABLE bulletins.issues ADD CONSTRAINT fk_issue_public_revision
    FOREIGN KEY (id, current_published_revision_id) REFERENCES bulletins.revisions(issue_id, id)
    DEFERRABLE INITIALLY DEFERRED;
