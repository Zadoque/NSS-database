ALTER TABLE cms.posts ADD CONSTRAINT fk_post_draft_revision
    FOREIGN KEY (id, current_draft_revision_id) REFERENCES cms.post_revisions(post_id, id)
    DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE cms.posts ADD CONSTRAINT fk_post_published_revision
    FOREIGN KEY (id, current_published_revision_id) REFERENCES cms.post_revisions(post_id, id)
    DEFERRABLE INITIALLY DEFERRED;
